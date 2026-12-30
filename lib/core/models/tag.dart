/// Dive tag (reusable, like buddies).
library;

class Tag {
  final int id;
  final String name;
  const Tag({required this.id, required this.name});
}

/// Does a tag called [name] mark cave dives? It has the word, alone or with
/// others ("full cave"), in one of the app's languages; "cavern" isn't a cave.
bool isCaveTag(String name) => name
    .toLowerCase()
    .split(RegExp(r'[^\p{L}]+', unicode: true))
    .any(const {
      'cave', 'caves', 'cueva', 'cuevas', 'cova', 'coves', //
      'grotte', 'grottes', 'leize', 'leizea',
    }.contains);

/// Where an inherited (automatic) tag of a dive comes from.
enum TagSource { site, diveType }

/// Tag a dive gets from its site or its dive type, not set by hand.
class InheritedTag {
  final Tag tag;
  final TagSource source;
  const InheritedTag(this.tag, this.source);
}
