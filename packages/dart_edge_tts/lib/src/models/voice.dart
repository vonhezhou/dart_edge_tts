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

  @JsonKey(name: "Locale")
  @override
  final String locale;

  String get language => locale.split('-').first;

  @JsonKey(name: "Gender")
  @override
  final String gender;

  @JsonKey(name: "Status")
  @override
  final String status;

  @JsonKey(name: "VoiceTag")
  @override
  final VoiceTag? voiceTag;

  /// returned in v1 api only
  @JsonKey(name: "SampleRateHertz", defaultValue: "")
  @override
  final String sampleRateHertz;

  /// returned in v1 api only
  @JsonKey(name: "SuggestedCodec", defaultValue: "")
  @override
  final String suggestedCodec;

  /// returned in v1 api only
  @JsonKey(name: "FriendlyName", defaultValue: "")
  @override
  final String friendlyName;

  /// requturned in v2 api
  @JsonKey(name: "DisplayName", defaultValue: "")
  @override
  final String displayName;

  /// requturned in v2 api
  @JsonKey(name: "LocalName", defaultValue: "")
  @override
  final String localName;

  /// requturned in v2 api
  @JsonKey(name: "LocaleName", defaultValue: "")
  @override
  final String localeName;

  /// returned in v2 api only
  @JsonKey(name: "VoiceType", defaultValue: "")
  @override
  final String voiceType;

  /// returned in v2 api
  @JsonKey(name: "WordsPerMinute", defaultValue: "")
  @override
  final String wordsPerMinute;

  Voice({
    required this.name,
    required this.shortName,
    required this.locale,
    required this.gender,
    required this.status,
    this.displayName = "",
    this.localName = "",
    this.localeName = "",
    this.wordsPerMinute = "",
    this.sampleRateHertz = "",
    this.voiceType = "",
    this.suggestedCodec = "",
    this.friendlyName = "",
    this.voiceTag,
  });

  factory Voice.fromJson(Map<String, dynamic> json) => _$VoiceFromJson(json);

  Map<String, dynamic> toJson() => _$VoiceToJson(this);
}
