///|
/// No process IO is performed by argument parsing, including help and errors.
pub(all) enum Cli {
  ShowText(String)
  CheckFile(path~ : String, json~ : Bool)
  UsageError(Report, json~ : Bool)
}

///|
pub fn parse_cli(argv : ArrayView[String]) -> Cli {
  let cmd = @argparse.Command(
    "agenttracecheck",
    version="0.1.0",
    about="Validate a local v1 JSONL trace offline. Exit 0 pass, 1 violation, 2 invalid or incomplete input.",
    flags=[@argparse.FlagArg("json", about="Write one JSON report to stdout")],
    positionals=[
      @argparse.PositionArg(
        "trace",
        about="Path to a local JSONL file",
        num_args=@argparse.ValueRange::single(),
      ),
    ],
  )
  match cmd.parse_outcome(argv~) {
    Help(text) | Version(text) => return ShowText(text)
    Parsed(matches) =>
      if matches.values.get("trace") is Some([path]) && !path.is_empty() {
        return CheckFile(path~, json=matches.flags.get("json") == Some(true))
      }
    Failed(_) => ()
  }
  let problem = location().issue(
    Usage,
    "expected agenttracecheck [--json] <trace>, use --help for details",
  )
  UsageError(
    State::initial().report(Some(problem)),
    json=argv.contains("--json"),
  )
}

///|
/// A read failure is not EOF. Do not validate a partially read final row or
/// replace an earlier, already established diagnostic.
pub fn Checker::read_failed(self : Checker) -> Report {
  if self.result is Some(report) {
    return report
  }
  let problem = location().issue(
    InputFile,
    "cannot read input, expected a readable local regular file",
  )
  ignore(self.reject(problem))
  self.finish()
}
