///|
async test "read the handoff fixtures through the native file and argument adapters" {
  for
    (file, expected, prefix) in [
      ("normal", 0, "PASS"),
      ("takeover-denied", 0, "PASS"),
      ("takeover-committed", 1, "VIOLATION R001 at line 4"),
      ("resume-new", 0, "PASS"),
      ("resume-stale", 1, "VIOLATION R002 at line 5"),
      ("malformed-tail", 2, "INVALID I001 at line 2"),
      ("incomplete-attempt", 2, "INVALID I020 at line 2"),
      ("out-of-order", 2, "INVALID I010 at line 2 seq=3"),
    ] {
    let path = "examples/\{file}.jsonl"
    let original = @fs.read_binary(path)
    let (text, status) = run_cli([path])
    @test.assert_eq(status, expected)
    assert_true(text.has_prefix(prefix))
    let (raw, code) = run_cli(["--json", path])
    @test.assert_eq(code, expected)
    let json = @json.parse(raw)
    guard json is Object(report) else { fail("expected JSON object") }
    @test.assert_eq(
      report.get("exit_code"),
      Some(Json::number(expected.to_double())),
    )
    @test.assert_eq(@fs.read_binary(path), original)
  }
}

///|
async test "help, usage, directory and nonexistent input give deliberate statuses" {
  let (help, status) = run_cli(["--help"])
  @test.assert_eq(status, 0)
  assert_true(help.contains("--json"))
  let (usage, usage_status) = run_cli([])
  @test.assert_eq(usage_status, 2)
  assert_true(usage.has_prefix("INVALID I023"))
  for path in ["examples", "examples/never-created"] {
    let (output, code) = run_cli([path, "--json"])
    @test.assert_eq(code, 2)
    assert_true(output.contains("\"rule\":\"I022\""))
    assert_false(output.contains(path))
  }
}
