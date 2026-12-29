///|
/// Machine-readable rules. The code is stable across changes in wording.
pub(all) enum Rule {
  InvalidJson
  DuplicateKey
  UnsupportedVersion
  MissingField
  InvalidField
  UnexpectedField
  UnknownType
}

///|
pub fn Rule::code(self : Rule) -> String {
  match self {
    InvalidJson => "I001"
    DuplicateKey => "I002"
    UnsupportedVersion => "I003"
    MissingField => "I004"
    InvalidField => "I005"
    UnexpectedField => "I006"
    UnknownType => "I007"
  }
}

///|
/// Physical line and independently validated fields. No raw line is retained.
pub struct Location {
  line : Int32?
  seq : Int32?
  event_id : String?
  event_type : String?
  epoch : Int32?
  task_id : String?
  attempt_id : String?
}

///|
pub struct Diagnostic {
  rule : Rule
  reason : String
  at : Location
  related_line : Int32?
}

///|
fn location(line? : Int32) -> Location {
  {
    line,
    seq: None,
    event_id: None,
    event_type: None,
    epoch: None,
    task_id: None,
    attempt_id: None,
  }
}

///|
fn Location::issue(
  self : Location,
  rule : Rule,
  reason : String,
  related_line? : Int32,
) -> Diagnostic {
  { rule, reason, at: self, related_line, }
}
