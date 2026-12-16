/// Parses a nullable Supabase timestamp without throwing.
///
/// Schema columns with defaults can still be NULL on older/imported rows.
/// Falling back to the Unix epoch keeps list screens usable instead of making
/// one malformed row fail the entire load.
DateTime parseJsonDateTime(dynamic value) {
  if (value is DateTime) return value;
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value) ?? DateTime.utc(1970);
  }
  return DateTime.utc(1970);
}
