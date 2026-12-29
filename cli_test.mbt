///|
test "CLI accepts one local path and JSON on either side" {
  let file = "合成 轨迹.jsonl"
  for argv in [[file, "--json"], ["--json", file]] {
    guard @agenttracecheck.parse_cli(argv) is CheckFile(path~, json~) else {
      fail("expected a file")
    }
    @test.assert_eq(path, file)
    assert_true(json)
  }
  assert_true(@agenttracecheck.parse_cli([file]) is CheckFile(json=false, ..))
  assert_true(
    @agenttracecheck.parse_cli(["--", "--json"])
    is CheckFile(path="--json", json=false),
  )
}

///|
test "help and version never require a trace" {
  for argv in [["--help"], ["-h"], ["--version"], ["-V"]] {
    assert_true(@agenttracecheck.parse_cli(argv) is ShowText(_))
  }
}

///|
test "usage failures retain JSON selection and cannot accidentally check a file" {
  for
    argv in [
      [],
      [""],
      ["--unknown"],
      ["x", "y"],
      ["--json"],
      ["--json", "--bogus", "x"],
    ] {
    guard @agenttracecheck.parse_cli(argv) is UsageError(report, json~) else {
      fail("expected a usage error")
    }
    expect_issue(report, "I023", None)
    @test.assert_eq(json, argv.contains("--json"))
  }
}

///|
test "IO errors keep the accepted prefix and cannot override a known violation" {
  let partial = @agenttracecheck.Checker()
  assert_true(partial.feed(@utf8.encode(start_row + "\n{")))
  let failure = partial.read_failed()
  expect_issue(failure, "I022", None)
  @test.assert_eq(failure.accepted_events, 1)
  expect_issue(partial.finish(), "I022", None)
  let bad = @agenttracecheck.Checker()
  assert_false(bad.feed(@utf8.encode(violation_trace + "\n")))
  expect_issue(bad.read_failed(), "R001", Some(4))
}
