import 'package:freezed_annotation/freezed_annotation.dart';

part 'voice.freezed.dart';
part 'voice.g.dart';

/// VoiceTag data.
@JsonSerializable()
@freezed
class VoiceTag with _$VoiceTag {
  @JsonKey(name: "ContentCategories", defaultValue: [])
  @override
  final List<String> contentCategories;

  @JsonKey(name: "VoicePersonalities", defaultValue: [])
  @override
  final List<String> voicePersonalities;

  @JsonKey(name: "TailoredScenarios", defaultValue: [])
  @override
  final List<String> tailoredScenarios;

  const VoiceTag({
    this.contentCategories = const [],
    this.voicePersonalities = const [],
    this.tailoredScenarios = const [],
  });

  factory VoiceTag.fromJson(Map<String, dynamic> json) =>
      _$VoiceTagFromJson(json);

  Map<String, dynamic> toJson() => _$VoiceTagToJson(this);
}

/// Voice data.
@JsonSerializable()
@freezed
class Voice with _$Voice {
  @JsonKey(name: "Name")
  @override
  final String name;

  @JsonKey(name: "ShortName")
  @override
  final String shortName;

  @JsonKey(name: "DisplayName")
  @override
  final String displayName;

  @JsonKey(name: "LocalName")
  @override
  final String localName;

  @JsonKey(name: "LocaleName")
  @override
  final String localeName;

  @JsonKey(name: "Locale")
  @override
  final String locale;

  @JsonKey(name: "Gender")
  @override
  final String gender;

  @JsonKey(name: "WordsPerMinute", defaultValue: "140")
  @override
  final String wordsPerMinute;

  @JsonKey(name: "Status")
  @override
  final String status;

  @JsonKey(name: "SampleRateHertz")
  @override
  final String sampleRateHertz;

  @JsonKey(name: "VoiceType")
  @override
  final String voiceType;

  @JsonKey(name: "VoiceTag")
  @override
  final VoiceTag? voiceTag;

  String get language => locale.split('-').first;
  Voice({
    required this.name,
    required this.shortName,
    required this.displayName,
    required this.localName,
    required this.localeName,
    required this.locale,
    required this.gender,
    required this.wordsPerMinute,
    required this.status,
    required this.sampleRateHertz,
    required this.voiceType,
    this.voiceTag,
  });

  factory Voice.fromJson(Map<String, dynamic> json) => _$VoiceFromJson(json);

  Map<String, dynamic> toJson() => _$VoiceToJson(this);
}
