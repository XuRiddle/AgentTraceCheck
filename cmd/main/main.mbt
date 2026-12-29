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
async fn main {
  let argv = @env.args()
  let (report, json) = match @trace.parse_cli(argv[1:]) {
    ShowText(text) => {
      @stdio.stdout.text.write(text + "\n")
      return
    }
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
  @stdio.stdout.text.write(output + "\n")
  @env.exit(report.status.exit_code())
}
