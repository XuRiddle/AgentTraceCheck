///|
/// Only a partial physical line is buffered across reads. Event IDs and
/// lifecycle records are still retained for exact whole-trace checks.
struct Checker {
  mut state : State
  partial : @buffer.Buffer
  mut result : Report?
}

///|
pub fn Checker::Checker() -> Checker {
  { state: State::initial(), partial: @buffer.Buffer(), result: None, }
}

///|
fn Checker::reject(self : Checker, problem : Diagnostic) -> Bool {
  self.result = Some(self.state.report(Some(problem)))
  false
}

///|
fn Checker::consume(self : Checker, bytes : BytesView) -> Bool {
  let line = self.state.accepted_events() + 1
  if bytes.has_prefix(b"\xef\xbb\xbf") {
    return self.reject(
      location(line~).issue(InvalidEncoding, "UTF-8 BOM is not permitted"),
    )
  }
  let text = @utf8.decode(bytes, ignore_bom=false) catch {
    _ =>
      return self.reject(
        location(line~).issue(InvalidEncoding, "invalid UTF-8"),
      )
  }
  let event = match parse_event(text, line~) {
    Ok(event) => event
    Err(problem) => return self.reject(problem)
  }
  match self.state.step(event) {
    Err(problem) => self.reject(problem)
    Ok(next) => {
      self.state = next
      true
    }
  }
}

///|
/// Feed arbitrary byte chunks, stopping at the first error. False means no
/// further bytes can be accepted. A single trailing LF creates no extra row.
pub fn Checker::feed(self : Checker, chunk : BytesView) -> Bool {
  if self.result is Some(_) {
    return false
  }
  let mut rest = chunk
  while !rest.is_empty() {
    if self.state.accepted_events() == 2147483647 {
      return self.reject(
        location().issue(Sequence, "trace exceeds v1 sequence range"),
      )
    }
    let size = rest.find(b"\n").unwrap_or(rest.length())
    if size > 65536 - self.partial.length() {
      let line = self.state.accepted_events() + 1
      return self.reject(
        location(line~).issue(LineTooLong, "line exceeds 65536 bytes"),
      )
    }
    if size == rest.length() {
      self.partial.write_bytesview(rest)
      break
    }
    if self.partial.is_empty() {
      if !self.consume(rest[:size]) {
        return false
      }
    } else {
      self.partial.write_bytesview(rest[:size])
      let row = self.partial.to_bytes()
      self.partial.reset()
      if !self.consume(row) {
        return false
      }
    }
    rest = rest[size + 1:]
  }
  true
}

///|
/// Finalize a stream once. Later calls reproduce the same report.
pub fn Checker::finish(self : Checker) -> Report {
  if self.result is Some(report) {
    return report
  }
  if !self.partial.is_empty() {
    ignore(self.consume(self.partial.to_bytes()))
    self.partial.reset()
    if self.result is Some(report) {
      return report
    }
  }
  let report = self.state.report(self.state.check_end())
  self.result = Some(report)
  report
}

///|
/// Validate a complete in-memory JSONL document without filesystem access.
pub fn validate(text : StringView) -> Report {
  let checker = Checker()
  ignore(checker.feed(@utf8.encode(text)))
  checker.finish()
}
