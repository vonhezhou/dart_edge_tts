import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';

part 'audio_metadata_parser.freezed.dart';
part 'audio_metadata_parser.g.dart';

@freezed
@JsonSerializable()
class AudioMetadataParser with _$AudioMetadataParser {
  @JsonKey(name: 'Metadata')
  @override
  final List<AudioMetadataItem> metadataList;

  AudioMetadataParser({required this.metadataList});

  factory AudioMetadataParser.fromJson(Map<String, dynamic> json) =>
      _$AudioMetadataParserFromJson(json);
  Map<String, dynamic> toJson() => _$AudioMetadataParserToJson(this);

  factory AudioMetadataParser.fromJsonString(String jsonString) =>
      AudioMetadataParser.fromJson(json.decode(jsonString));
  String toJsonString() => json.encode(toJson());
}

@freezed
@JsonSerializable()
class AudioMetadataItem with _$AudioMetadataItem {
  @JsonKey(name: 'Type')
  @override
  final String type;

  @JsonKey(name: 'Data')
  @override
  final MetadataDataField data;

  const AudioMetadataItem({required this.type, required this.data});

  factory AudioMetadataItem.fromJson(Map<String, dynamic> json) =>
      _$AudioMetadataItemFromJson(json);

  Map<String, dynamic> toJson() => _$AudioMetadataItemToJson(this);
}

@freezed
@JsonSerializable()
class MetadataDataField with _$MetadataDataField {
  @JsonKey(name: 'Offset')
  @override
  final int offset;

  @JsonKey(name: 'Duration')
  @override
  final int duration;

  @JsonKey(name: 'text')
  @override
  final MetaDataTextField text;

  const MetadataDataField({
    required this.offset,
    required this.duration,
    required this.text,
  });

  factory MetadataDataField.fromJson(Map<String, dynamic> json) =>
      _$MetadataDataFieldFromJson(json);
  Map<String, dynamic> toJson() => _$MetadataDataFieldToJson(this);
}

@freezed
@JsonSerializable()
class MetaDataTextField with _$MetaDataTextField {
  @JsonKey(name: 'Text')
  @override
  final String text;

  @JsonKey(name: 'Length')
  @override
  final int length;

  @JsonKey(name: 'BoundaryType')
  @override
  final String boundaryType;

  const MetaDataTextField({
    required this.text,
    required this.length,
    required this.boundaryType,
  });

  factory MetaDataTextField.fromJson(Map<String, dynamic> json) =>
      _$MetaDataTextFieldFromJson(json);
  Map<String, dynamic> toJson() => _$MetaDataTextFieldToJson(this);
}
