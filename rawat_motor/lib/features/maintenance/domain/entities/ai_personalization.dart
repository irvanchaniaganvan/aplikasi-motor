/// Preferensi tampilan dan gaya jawaban PitMate, tanpa menyimpan riwayat chat.
enum AiResponseStyle { casual, formal }

enum AiResponseLength { concise, detailed }

class AiPersonalization {
  const AiPersonalization({
    this.assistantName = 'PitMate',
    this.style = AiResponseStyle.casual,
    this.responseLength = AiResponseLength.concise,
  });

  final String assistantName;
  final AiResponseStyle style;
  final AiResponseLength responseLength;

  static const defaults = AiPersonalization();

  Map<String, dynamic> toJson() => {
    'assistant_name': assistantName,
    'style': style.name,
    'response_length': responseLength.name,
  };

  factory AiPersonalization.fromJson(Map<String, dynamic>? json) {
    final name = json?['assistant_name'];
    return AiPersonalization(
      assistantName: name is String && name.trim().isNotEmpty
          ? (name.trim().length > 24
                ? name.trim().substring(0, 24)
                : name.trim())
          : defaults.assistantName,
      style: AiResponseStyle.values.firstWhere(
        (value) => value.name == json?['style'],
        orElse: () => defaults.style,
      ),
      responseLength: AiResponseLength.values.firstWhere(
        (value) => value.name == json?['response_length'],
        orElse: () => defaults.responseLength,
      ),
    );
  }
}
