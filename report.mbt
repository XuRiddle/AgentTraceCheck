///|
pub(all) enum Status {
  Pass
  Violation
  Invalid
}

///|
pub fn Status::exit_code(self : Status) -> Int32 {
  match self {
    Pass => 0
    Violation => 1
    Invalid => 2
  }
}

///|
pub fn Status::name(self : Status) -> String {
  match self {
    Pass => "pass"
    Violation => "violation"
    Invalid => "invalid"
  }
}

///|
fn Mode::name(self : Mode) -> String {
  match self {
    Automatic => "automatic"
    Manual => "manual"
  }
}

///|
/// Statistics describe the accepted prefix, excluding a rejected event.
pub struct Report {
  status : Status
  accepted_events : Int32
  mode : Mode
  epoch : Int32
  tasks : Int32
  attempts : Int32
  committed : Int32
  denied : Int32
  diagnostic : Diagnostic?
}

///|
fn State::report(self : State, diagnostic : Diagnostic?) -> Report {
  let status = match diagnostic {
    None => Pass
    Some(
      {
        rule: ManualCommit
        | StaleCommit
        | DuplicateCommit
        | CommitAfterDenial,
        ..
      },
    ) => Violation
    Some(_) => Invalid
  }
  {
    status,
    accepted_events: self.accepted_events(),
    mode: self.mode,
    epoch: self.epoch,
    tasks: self.tasks.length(),
    attempts: self.attempts.length(),
    committed: self.committed,
    denied: self.denied,
    diagnostic,
  }
}

///|
/// Protocol nullability differs from the standard library's Option encoding.
fn[T : ToJson] nullable(value : T?) -> Json {
  match value {
    Some(x) => x.to_json()
    None => Json::null()
  }
}

///|
pub impl ToJson for Diagnostic with fn to_json(self) {
  {
    "rule": self.rule.code(),
    "reason": self.reason,
    "line": nullable(self.at.line),
    "seq": nullable(self.at.seq),
    "event_id": nullable(self.at.event_id),
    "type": nullable(self.at.event_type),
    "task_id": nullable(self.at.task_id),
    "attempt_id": nullable(self.at.attempt_id),
    "epoch": nullable(self.at.epoch),
    "related_line": nullable(self.related_line),
  }
}

///|
pub impl ToJson for Report with fn to_json(self) {
  {
    "report_version": 1,
    "status": self.status.name(),
    "exit_code": self.status.exit_code(),
    "accepted_events": self.accepted_events,
    "mode": self.mode.name(),
    "epoch": self.epoch,
    "tasks": self.tasks,
    "attempts": self.attempts,
    "committed": self.committed,
    "denied": self.denied,
    "diagnostic": nullable(self.diagnostic),
  }
}

///|
pub extend Report with ToJson::{to_json}

///|
pub fn Report::human(self : Report) -> String {
  let out = StringBuilder()
  match self.status {
    Pass => out.write_string("PASS")
    Violation => out.write_string("VIOLATION")
    Invalid => out.write_string("INVALID")
  }
  if self.diagnostic is Some(d) {
    out.write_string(" \{d.rule.code()}")
    if d.at.line is Some(line) {
      out.write_string(" at line \{line}")
    }
    if d.at.seq is Some(seq) {
      out.write_string(" seq=\{seq}")
    }
    if d.at.event_id is Some(id) {
      out.write_string(" event_id=\{id}")
    }
    if d.at.event_type is Some(kind) {
      out.write_string(" type=\{kind}")
    }
    if d.at.task_id is Some(id) {
      out.write_string(" task_id=\{id}")
    }
    if d.at.attempt_id is Some(id) {
      out.write_string(" attempt_id=\{id}")
    }
    if d.at.epoch is Some(epoch) {
      out.write_string(" epoch=\{epoch}")
    }
    out.write_string("\n  \{d.reason}")
    if d.related_line is Some(line) {
      out.write_string(" (related line \{line})")
    }
  }
  out.write_string(
    "\n  accepted_events=\{self.accepted_events} mode=\{self.mode.name()} epoch=\{self.epoch}",
  )
  out.write_string(
    " tasks=\{self.tasks} attempts=\{self.attempts} committed=\{self.committed} denied=\{self.denied}",
  )
  out.to_string()
}
