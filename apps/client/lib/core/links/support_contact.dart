/// The teacher's contact link from [raw] (`Env.supportContact`): a full
/// `mailto:`, `https:` or `tel:` link, or null when there is none to show.
Uri? supportContactUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  return switch (uri?.scheme) {
    'https' when uri!.host.isNotEmpty => uri,
    'mailto' || 'tel' when uri!.path.isNotEmpty => uri,
    _ => null,
  };
}
