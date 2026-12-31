/*
 * The instruction counter of the Mac perf guards: a GDExtension class, FeFrameCounter (RefCounted), that reads the
 * instructions the calling thread has retired. macOS counts them without root, but only from inside the process.
 *
 *   instructions() -> int    the calling thread's count so far; -1 once the counter is broken
 *   error() -> String        "" while healthy, else why it is broken
 *
 * The system call behind it, thread_selfcounts, is undocumented, so nothing is taken on trust: at load a loop of a known
 * length must count plausibly, and every read must succeed, be above zero and be above the thread's last one. The first
 * failure stays, and no number is handed out after it.
 *
 * Built by build.sh beside this file, on the machine that runs it. Plain C against gdextension_interface.h, which is the
 * pinned Godot's own (`Godot --headless --dump-gdextension-interface`, unchanged, its licence at the top).
 * FE_BREAK stands a faulty system call in for the real one; only `build.sh --broken` defines it, and only the tests use
 * those builds: 1 every read errors, 2 reads zero, 3 stands still, 4 reads half, 6 reads double, 5 the first read after
 * the load-time check reads zero and the rest true, 7 each of the first 40 plays of that check reads over (a sound
 * counter on a busy machine), 8 its first play reads under and the rest true. FE_BREAK_LATE: only once that check has
 * passed.
 */
#include <errno.h>
#include <pthread.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "gdextension_interface.h"

#if !defined(__aarch64__) && !defined(__x86_64__)
#error "the load-time check has a loop for arm64 and x86_64 only"
#endif

/* Exported by libsystem_kernel, declared by no public header (XNU: thread_selfcounts, THSC_CPI). */
extern int thread_selfcounts(uint32_t kind, void *buf, size_t size);
#define SELFCOUNTS_CPI 1
struct selfcounts_cpi {
	uint64_t instructions;
	uint64_t cycles;
};

/*
 * The load-time check. The loop is two instructions a turn (subtract, branch), written in assembly so no compiler can
 * change the number: a sound counter cannot count fewer, so one play under it fails at once. It can count more, by the
 * instructions of the reads themselves (about 1500) and of any interrupt taken in between: on a busy machine (load about
 * 25, M2 Max) one play read up to 412000 over natively and 932000 under Rosetta. So a play over the 5 % is played again,
 * up to 50 times, and the first one inside the bounds passes: a quiet machine plays it once, and at load 31 the slowest
 * of 1.7 million checks (P-cores, E-cores, Rosetta) passed on its 18th. Cycles, nanoseconds or a scaled count are
 * outside the bounds every time.
 */
#define CHECK_TURNS 1000000
#define CHECK_INSTRUCTIONS (2 * CHECK_TURNS)
#define CHECK_SLACK (CHECK_INSTRUCTIONS / 20)
#define CHECK_PLAYS 50

/* ---- the failure ------------------------------------------------------------------------------------------------- */

static pthread_mutex_t failure_lock = PTHREAD_MUTEX_INITIALIZER;
static char failure[256];

static void fail(const char *format, ...) {
	pthread_mutex_lock(&failure_lock);
	if (failure[0] == '\0') {
		va_list args;
		va_start(args, format);
		vsnprintf(failure, sizeof failure, format, args);
		va_end(args);
	}
	pthread_mutex_unlock(&failure_lock);
}

static void copy_failure(char *into, size_t size) {
	pthread_mutex_lock(&failure_lock);
	snprintf(into, size, "%s", failure);
	pthread_mutex_unlock(&failure_lock);
}

static int broken(void) {
	pthread_mutex_lock(&failure_lock);
	const int failed = failure[0] != '\0';
	pthread_mutex_unlock(&failure_lock);
	return failed;
}

/* ---- reading ----------------------------------------------------------------------------------------------------- */

/* The calling thread's last good reading. */
static _Thread_local uint64_t last_reading;

#ifdef FE_BREAK
static int check_passed;
#endif

/* One raw reading: 0, or -1 with errno set. */
static int sample(uint64_t *instructions) {
	struct selfcounts_cpi counts = {0, 0};
	if (thread_selfcounts(SELFCOUNTS_CPI, &counts, sizeof counts) != 0) {
		return -1;
	}
	*instructions = counts.instructions;
#ifdef FE_BREAK
#ifdef FE_BREAK_LATE
	if (!check_passed) {
		return 0;
	}
#endif
#if FE_BREAK == 1
	errno = ENOTSUP;
	return -1;
#elif FE_BREAK == 2
	*instructions = 0;
#elif FE_BREAK == 3
	*instructions = last_reading ? last_reading : 1;
#elif FE_BREAK == 4
	*instructions /= 2;
#elif FE_BREAK == 5
	static int spent;
	if (!spent) {
		spent = 1;
		*instructions = 0;
	}
#elif FE_BREAK == 6
	*instructions *= 2;
#elif FE_BREAK == 7
	/* Two reads a play, each 500000 further on than the last. */
	static int reads;
	static uint64_t extra;
	if (reads < 80) {
		reads++;
		extra += 500000;
	}
	*instructions += extra;
#elif FE_BREAK == 8
	static int reads;
	if (++reads == 2) {
		*instructions -= 1500000;
	}
#endif
#endif
	return 0;
}

/* The calling thread's count, or -1 with the failure recorded. */
static int64_t read_count(void) {
	if (broken()) {
		return -1;
	}
	uint64_t now = 0;
	if (sample(&now) != 0) {
		fail("thread_selfcounts failed: %s (errno %d)", strerror(errno), errno);
		return -1;
	}
	if (now == 0) {
		fail("thread_selfcounts read zero instructions");
		return -1;
	}
	if (now <= last_reading) {
		fail("the instruction count stood still: read %llu after %llu", (unsigned long long)now,
				(unsigned long long)last_reading);
		return -1;
	}
	last_reading = now;
	return (int64_t)now;
}

static void loop(uint64_t turns) {
#if defined(__aarch64__)
	__asm__ volatile("1:\n\tsubs %0, %0, #1\n\tb.ne 1b" : "+r"(turns) : : "cc");
#else
	__asm__ volatile("1:\n\tdecq %0\n\tjne 1b" : "+r"(turns) : : "cc");
#endif
}

static void check_at_load(void) {
	int64_t least = INT64_MAX;
	for (int play = 0; play < CHECK_PLAYS; play++) {
		const int64_t before = read_count();
		loop(CHECK_TURNS);
		const int64_t after = read_count();
		if (before < 0 || after < 0) {
			return;
		}
		const int64_t counted = after - before;
		if (counted < CHECK_INSTRUCTIONS) {
			fail("implausible count: a loop of %d instructions read %lld, fewer than it retires", CHECK_INSTRUCTIONS,
					(long long)counted);
			return;
		}
		if (counted <= CHECK_INSTRUCTIONS + CHECK_SLACK) {
#ifdef FE_BREAK
			check_passed = 1;
#endif
			return;
		}
		least = counted < least ? counted : least;
	}
	fail("implausible count: a loop of %d instructions read %lld at its least in %d plays (it must read %d to %d)",
			CHECK_INSTRUCTIONS, (long long)least, CHECK_PLAYS, CHECK_INSTRUCTIONS,
			CHECK_INSTRUCTIONS + CHECK_SLACK);
}

/* ---- the Godot class --------------------------------------------------------------------------------------------- */

/* A String and a StringName are each one pointer. */
typedef struct {
	void *opaque;
} GodotString;

static GDExtensionClassLibraryPtr library;
static GDExtensionInterfaceStringNameNewWithUtf8Chars new_name;
static GDExtensionInterfaceStringNewWithUtf8Chars new_string;
static GDExtensionInterfaceClassdbConstructObject construct_object;
static GDExtensionInterfaceObjectSetInstance set_instance;
static GDExtensionInterfaceClassdbRegisterExtensionClass4 register_class;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod register_method;
static GDExtensionInterfaceClassdbUnregisterExtensionClass unregister_class;
static GDExtensionPtrDestructor destroy_name;
static GDExtensionPtrDestructor destroy_string;
static GDExtensionVariantFromTypeConstructorFunc variant_from_int;
static GDExtensionVariantFromTypeConstructorFunc variant_from_string;

#define CLASS_NAME "FeFrameCounter"

/* The class holds no state: every instance points here. */
static char instance;

static GDExtensionObjectPtr create_instance(void *userdata, GDExtensionBool notify) {
	GodotString parent, name;
	new_name(&parent, "RefCounted");
	new_name(&name, CLASS_NAME);
	/* construct_object sends POSTINITIALIZE itself; construct_object2 would leave that to us. */
	GDExtensionObjectPtr object = construct_object(&parent);
	set_instance(object, &name, &instance);
	destroy_name(&parent);
	destroy_name(&name);
	return object;
}

static void free_instance(void *userdata, GDExtensionClassInstancePtr freed) {
}

static void call_instructions(void *userdata, GDExtensionClassInstancePtr self, const GDExtensionConstVariantPtr *args,
		GDExtensionInt count, GDExtensionVariantPtr result, GDExtensionCallError *error) {
	int64_t value = read_count();
	variant_from_int(result, &value);
}

static void call_error(void *userdata, GDExtensionClassInstancePtr self, const GDExtensionConstVariantPtr *args,
		GDExtensionInt count, GDExtensionVariantPtr result, GDExtensionCallError *error) {
	char why[sizeof failure];
	copy_failure(why, sizeof why);
	GodotString text;
	new_string(&text, why);
	variant_from_string(result, &text);
	destroy_string(&text);
}

/* No ptrcall: only a statically typed caller takes it, and GDScript cannot name a class loaded at run time. */
static void add_method(const char *method, GDExtensionVariantType returns, GDExtensionClassMethodCall call) {
	GodotString class_name, method_name, none, hint;
	new_name(&class_name, CLASS_NAME);
	new_name(&method_name, method);
	new_name(&none, "");
	new_string(&hint, "");
	GDExtensionPropertyInfo result = {returns, &none, &none, 0, &hint, 6 /* PROPERTY_USAGE_DEFAULT */};
	GDExtensionClassMethodInfo info = {0};
	info.name = &method_name;
	info.call_func = call;
	info.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT;
	info.has_return_value = 1;
	info.return_value_info = &result;
	register_method(library, &class_name, &info);
	destroy_name(&class_name);
	destroy_name(&method_name);
	destroy_name(&none);
	destroy_string(&hint);
}

static void initialize(void *userdata, GDExtensionInitializationLevel level) {
	if (level != GDEXTENSION_INITIALIZATION_SCENE) {
		return;
	}
	GodotString parent, name;
	new_name(&parent, "RefCounted");
	new_name(&name, CLASS_NAME);
	GDExtensionClassCreationInfo4 info = {0};
	info.is_exposed = 1;
	info.create_instance_func = create_instance;
	info.free_instance_func = free_instance;
	register_class(library, &name, &parent, &info);
	destroy_name(&parent);
	destroy_name(&name);
	add_method("instructions", GDEXTENSION_VARIANT_TYPE_INT, call_instructions);
	add_method("error", GDEXTENSION_VARIANT_TYPE_STRING, call_error);
	check_at_load();
}

static void deinitialize(void *userdata, GDExtensionInitializationLevel level) {
	if (level != GDEXTENSION_INITIALIZATION_SCENE) {
		return;
	}
	GodotString name;
	new_name(&name, CLASS_NAME);
	unregister_class(library, &name);
	destroy_name(&name);
}

__attribute__((visibility("default"))) GDExtensionBool fe_frame_counter_init(
		GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr p_library,
		GDExtensionInitialization *r_initialization) {
	library = p_library;
	new_name = (GDExtensionInterfaceStringNameNewWithUtf8Chars)get_proc_address("string_name_new_with_utf8_chars");
	new_string = (GDExtensionInterfaceStringNewWithUtf8Chars)get_proc_address("string_new_with_utf8_chars");
	construct_object = (GDExtensionInterfaceClassdbConstructObject)get_proc_address("classdb_construct_object");
	set_instance = (GDExtensionInterfaceObjectSetInstance)get_proc_address("object_set_instance");
	register_class = (GDExtensionInterfaceClassdbRegisterExtensionClass4)get_proc_address("classdb_register_extension_class4");
	register_method = (GDExtensionInterfaceClassdbRegisterExtensionClassMethod)get_proc_address(
			"classdb_register_extension_class_method");
	unregister_class = (GDExtensionInterfaceClassdbUnregisterExtensionClass)get_proc_address(
			"classdb_unregister_extension_class");
	GDExtensionInterfaceVariantGetPtrDestructor destructor =
			(GDExtensionInterfaceVariantGetPtrDestructor)get_proc_address("variant_get_ptr_destructor");
	GDExtensionInterfaceGetVariantFromTypeConstructor from_type =
			(GDExtensionInterfaceGetVariantFromTypeConstructor)get_proc_address("get_variant_from_type_constructor");
	if (!new_name || !new_string || !construct_object || !set_instance || !register_class || !register_method ||
			!unregister_class || !destructor || !from_type) {
		return 0;
	}
	destroy_name = destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
	destroy_string = destructor(GDEXTENSION_VARIANT_TYPE_STRING);
	variant_from_int = from_type(GDEXTENSION_VARIANT_TYPE_INT);
	variant_from_string = from_type(GDEXTENSION_VARIANT_TYPE_STRING);
	r_initialization->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	r_initialization->userdata = NULL;
	r_initialization->initialize = initialize;
	r_initialization->deinitialize = deinitialize;
	return 1;
}
