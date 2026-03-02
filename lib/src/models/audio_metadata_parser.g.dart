// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'audio_metadata_parser.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AudioMetadataParser _$AudioMetadataParserFromJson(Map<String, dynamic> json) =>
    AudioMetadataParser(
      metadataList: (json['Metadata'] as List<dynamic>)
          .map((e) => AudioMetadataItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$AudioMetadataParserToJson(
  AudioMetadataParser instance,
) => <String, dynamic>{'Metadata': instance.metadataList};

AudioMetadataItem _$AudioMetadataItemFromJson(Map<String, dynamic> json) =>
    AudioMetadataItem(
      type: json['Type'] as String,
      data: MetadataDataField.fromJson(json['Data'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$AudioMetadataItemToJson(AudioMetadataItem instance) =>
    <String, dynamic>{'Type': instance.type, 'Data': instance.data};

MetadataDataField _$MetadataDataFieldFromJson(Map<String, dynamic> json) =>
    MetadataDataField(
      offset: (json['Offset'] as num).toInt(),
      duration: (json['Duration'] as num).toInt(),
      text: MetaDataTextField.fromJson(json['text'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$MetadataDataFieldToJson(MetadataDataField instance) =>
    <String, dynamic>{
      'Offset': instance.offset,
      'Duration': instance.duration,
      'text': instance.text,
    };

MetaDataTextField _$MetaDataTextFieldFromJson(Map<String, dynamic> json) =>
    MetaDataTextField(
      text: json['Text'] as String,
      length: (json['Length'] as num).toInt(),
      boundaryType: json['BoundaryType'] as String,
    );

Map<String, dynamic> _$MetaDataTextFieldToJson(MetaDataTextField instance) =>
    <String, dynamic>{
      'Text': instance.text,
      'Length': instance.length,
      'BoundaryType': instance.boundaryType,
    };
