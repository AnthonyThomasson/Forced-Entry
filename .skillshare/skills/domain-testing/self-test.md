# The harness's own tests (`--self-test`)

Side file of `domain-testing`.

`--self-test` runs the harness's own tests (`tests/_harness/`, `internal: true`, hidden from normal runs) through
`tests/_harness/harness_suite.gd`. `python3 tools/test_coverage.py` (any `.py` tool on Windows: `py`) lists untested domains, unused switches and interfaces no test calls.
