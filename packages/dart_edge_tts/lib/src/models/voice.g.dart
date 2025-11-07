// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'voice.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VoiceTag _$VoiceTagFromJson(Map<String, dynamic> json) => VoiceTag(
  contentCategories:
      (json['ContentCategories'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      [],
  voicePersonalities:
      (json['VoicePersonalities'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      [],
  tailoredScenarios:
      (json['TailoredScenarios'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      [],
);

Map<String, dynamic> _$VoiceTagToJson(VoiceTag instance) => <String, dynamic>{
  'ContentCategories': instance.contentCategories,
  'VoicePersonalities': instance.voicePersonalities,
  'TailoredScenarios': instance.tailoredScenarios,
};

Voice _$VoiceFromJson(Map<String, dynamic> json) => Voice(
  name: json['Name'] as String,
  shortName: json['ShortName'] as String,
  displayName: json['DisplayName'] as String,
  localName: json['LocalName'] as String,
  localeName: json['LocaleName'] as String,
  locale: json['Locale'] as String,
  gender: json['Gender'] as String,
  wordsPerMinute: json['WordsPerMinute'] as String? ?? '140',
  status: json['Status'] as String,
  sampleRateHertz: json['SampleRateHertz'] as String,
  voiceType: json['VoiceType'] as String,
  voiceTag: json['VoiceTag'] == null
      ? null
      : VoiceTag.fromJson(json['VoiceTag'] as Map<String, dynamic>),
);

Map<String, dynamic> _$VoiceToJson(Voice instance) => <String, dynamic>{
  'Name': instance.name,
  'ShortName': instance.shortName,
  'DisplayName': instance.displayName,
  'LocalName': instance.localName,
  'LocaleName': instance.localeName,
  'Locale': instance.locale,
  'Gender': instance.gender,
  'WordsPerMinute': instance.wordsPerMinute,
  'Status': instance.status,
  'SampleRateHertz': instance.sampleRateHertz,
  'VoiceType': instance.voiceType,
  'VoiceTag': instance.voiceTag,
};
