///|
async fn read_trace(path : String, checker : @trace.Checker) -> @trace.Report {
  // Avoid opening FIFOs and devices. Recheck the actual handle after open.
  guard @fs.kind(path) is Regular else { return checker.read_failed() }
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  guard file.kind() is Regular else { return checker.read_failed() }
  while file.read() is Some(chunk) {
    if !checker.feed(chunk) {
      break
    }
  }
  checker.finish()
}

///|
async fn run_cli(argv : ArrayView[String]) -> (String, Int32) {
  let (report, json) = match @trace.parse_cli(argv) {
    ShowText(text) => return (text, 0)
    UsageError(report, json~) => (report, json)
    CheckFile(path~, json~) => {
      let checker = @trace.Checker()
      let report = read_trace(path, checker) catch {
        _ => checker.read_failed()
      }
      (report, json)
    }
  }
  let output = if json { report.to_json().stringify() } else { report.human() }
  (output, report.status.exit_code())
}

///|
async fn main {
  let argv = @env.args()
  let (output, exit_code) = run_cli(argv[1:])
  @stdio.stdout.text.write(output + "\n")
  @env.exit(exit_code)
}
