///|
/// Inspect the original numeric token. Rounding a decimal to a Double before
/// checking integrality could turn 1.00000000000000001 into a valid epoch.
fn positive_integer(value : Json?) -> Int32? {
  guard value is Some(Number(n, repr=Some(raw))) &&
    n >= 1 &&
    n <= 2147483647 &&
    raw.all(c => c is ('0'..<='9')) else {
    return None
  }
  Some(n.to_int())
}

///|
fn identifier(value : Json?) -> String? {
  guard value is Some(String(s)) &&
    s.length() >= 1 &&
    s.length() <= 128 &&
    s.all(c => {
      c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '.' | '_' | ':' | '/' | '-')
    }) else {
    return None
  }
  Some(s)
}

///|
fn Location::field_error(
  self : Location,
  obj : Map[String, Json],
  key : String,
  expected : String,
) -> Diagnostic {
  if obj.contains(key) {
    self.issue(InvalidField, "\{key} must be \{expected}")
  } else {
    self.issue(MissingField, "missing required field \{key}")
  }
}

///|
/// Decode one physical line without consulting earlier or later events.
pub fn parse_event(
  text : StringView,
  line~ : Int32,
) -> Result[Event, Diagnostic] {
  let here = location(line~)
  if text.contains("\n") || text.trim().is_empty() {
    return Err(
      here.issue(InvalidJson, "expected one JSON object per non-empty line"),
    )
  }
  let value = @json.parse(
    text,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    // Only a failed line is probed with the standard parser's permissive
    // key policy. Never replay its result or echo untrusted key contents.
    _ if @json.valid(text) =>
      return Err(here.issue(DuplicateKey, "duplicate JSON object key"))
    _ => return Err(here.issue(InvalidJson, "malformed JSON object"))
  }
  guard value is Object(obj) else {
    return Err(here.issue(InvalidJson, "event must be a JSON object"))
  }
  let at : Location = {
    line: Some(line),
    seq: positive_integer(obj.get("seq")),
    event_id: identifier(obj.get("event_id")),
    event_type: identifier(obj.get("type")),
    epoch: positive_integer(obj.get("epoch")),
    task_id: identifier(obj.get("task_id")),
    attempt_id: identifier(obj.get("attempt_id")),
  }
  guard positive_integer(obj.get("version")) is Some(version) else {
    return Err(at.field_error(obj, "version", "the integer 1"))
  }
  if version != 1 {
    return Err(
      at.issue(UnsupportedVersion, "unsupported version \{version}, expected 1"),
    )
  }
  let number = "an integer in 1..2147483647"
  let id = "a 1..128 character ID using only letters A-Z, a-z, digits or ._:/-"
  guard at.seq is Some(seq) else {
    return Err(at.field_error(obj, "seq", number))
  }
  guard at.event_id is Some(event_id) else {
    return Err(at.field_error(obj, "event_id", id))
  }
  guard at.event_type is Some(kind) else {
    return Err(at.field_error(obj, "type", "an event name"))
  }
  guard at.epoch is Some(epoch) else {
    return Err(at.field_error(obj, "epoch", number))
  }
  let action : Action = match kind {
    "human_takeover" => HumanTakeover
    "automation_resumed" => AutomationResumed
    "task_started"
    | "effect_attempted"
    | "effect_denied"
    | "effect_committed" => {
      guard at.task_id is Some(task_id) else {
        return Err(at.field_error(obj, "task_id", id))
      }
      if kind == "task_started" {
        TaskStarted(task_id)
      } else {
        guard at.attempt_id is Some(attempt_id) else {
          return Err(at.field_error(obj, "attempt_id", id))
        }
        match kind {
          "effect_attempted" => EffectAttempted(task_id~, attempt_id~)
          "effect_denied" => EffectDenied(task_id~, attempt_id~)
          _ => EffectCommitted(task_id~, attempt_id~)
        }
      }
    }
    _ => return Err(at.issue(UnknownType, "unknown event type \{kind}"))
  }
  // All required fields are now accounted for and keys are unique.
  let expected = match action {
    HumanTakeover | AutomationResumed => 5
    TaskStarted(_) => 6
    _ => 7
  }
  if obj.length() != expected {
    return Err(at.issue(UnexpectedField, "unexpected field for \{kind} in v1"))
  }
  Ok({ seq, event_id, epoch, action, })
}
