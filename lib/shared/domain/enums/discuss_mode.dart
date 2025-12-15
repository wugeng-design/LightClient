/// Discussion mode enumeration (only meaningful when lessonType = discussion)
enum DiscussMode {
  live(1),
  groupChat(2);

  const DiscussMode(this.value);
  final int value;

  static DiscussMode fromInt(int value) {
    return DiscussMode.values.firstWhere(
      (e) => e.value == value,
      orElse: () => DiscussMode.live,
    );
  }
}
