// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'voice.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$VoiceTag {

 List<String> get contentCategories; List<String> get voicePersonalities; List<String> get tailoredScenarios;
/// Create a copy of VoiceTag
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VoiceTagCopyWith<VoiceTag> get copyWith => _$VoiceTagCopyWithImpl<VoiceTag>(this as VoiceTag, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VoiceTag&&const DeepCollectionEquality().equals(other.contentCategories, contentCategories)&&const DeepCollectionEquality().equals(other.voicePersonalities, voicePersonalities)&&const DeepCollectionEquality().equals(other.tailoredScenarios, tailoredScenarios));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(contentCategories),const DeepCollectionEquality().hash(voicePersonalities),const DeepCollectionEquality().hash(tailoredScenarios));

@override
String toString() {
  return 'VoiceTag(contentCategories: $contentCategories, voicePersonalities: $voicePersonalities, tailoredScenarios: $tailoredScenarios)';
}


}

/// @nodoc
abstract mixin class $VoiceTagCopyWith<$Res>  {
  factory $VoiceTagCopyWith(VoiceTag value, $Res Function(VoiceTag) _then) = _$VoiceTagCopyWithImpl;
@useResult
$Res call({
 List<String> contentCategories, List<String> voicePersonalities, List<String> tailoredScenarios
});




}
/// @nodoc
class _$VoiceTagCopyWithImpl<$Res>
    implements $VoiceTagCopyWith<$Res> {
  _$VoiceTagCopyWithImpl(this._self, this._then);

  final VoiceTag _self;
  final $Res Function(VoiceTag) _then;

/// Create a copy of VoiceTag
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? contentCategories = null,Object? voicePersonalities = null,Object? tailoredScenarios = null,}) {
  return _then(VoiceTag(
contentCategories: null == contentCategories ? _self.contentCategories : contentCategories // ignore: cast_nullable_to_non_nullable
as List<String>,voicePersonalities: null == voicePersonalities ? _self.voicePersonalities : voicePersonalities // ignore: cast_nullable_to_non_nullable
as List<String>,tailoredScenarios: null == tailoredScenarios ? _self.tailoredScenarios : tailoredScenarios // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

}


/// Adds pattern-matching-related methods to [VoiceTag].
extension VoiceTagPatterns on VoiceTag {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({required TResult orElse(),}){
final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({required TResult orElse(),}) {final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  return null;

}
}

}


/// @nodoc
mixin _$Voice {

 String get name; String get shortName; String get locale; String get gender; String get status; VoiceTag? get voiceTag; String get sampleRateHertz; String get suggestedCodec; String get friendlyName; String get displayName; String get localName; String get localeName; String get voiceType; String get wordsPerMinute;
/// Create a copy of Voice
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VoiceCopyWith<Voice> get copyWith => _$VoiceCopyWithImpl<Voice>(this as Voice, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Voice&&(identical(other.name, name) || other.name == name)&&(identical(other.shortName, shortName) || other.shortName == shortName)&&(identical(other.locale, locale) || other.locale == locale)&&(identical(other.gender, gender) || other.gender == gender)&&(identical(other.status, status) || other.status == status)&&(identical(other.voiceTag, voiceTag) || other.voiceTag == voiceTag)&&(identical(other.sampleRateHertz, sampleRateHertz) || other.sampleRateHertz == sampleRateHertz)&&(identical(other.suggestedCodec, suggestedCodec) || other.suggestedCodec == suggestedCodec)&&(identical(other.friendlyName, friendlyName) || other.friendlyName == friendlyName)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.localName, localName) || other.localName == localName)&&(identical(other.localeName, localeName) || other.localeName == localeName)&&(identical(other.voiceType, voiceType) || other.voiceType == voiceType)&&(identical(other.wordsPerMinute, wordsPerMinute) || other.wordsPerMinute == wordsPerMinute));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,name,shortName,locale,gender,status,voiceTag,sampleRateHertz,suggestedCodec,friendlyName,displayName,localName,localeName,voiceType,wordsPerMinute);

@override
String toString() {
  return 'Voice(name: $name, shortName: $shortName, locale: $locale, gender: $gender, status: $status, voiceTag: $voiceTag, sampleRateHertz: $sampleRateHertz, suggestedCodec: $suggestedCodec, friendlyName: $friendlyName, displayName: $displayName, localName: $localName, localeName: $localeName, voiceType: $voiceType, wordsPerMinute: $wordsPerMinute)';
}


}

/// @nodoc
abstract mixin class $VoiceCopyWith<$Res>  {
  factory $VoiceCopyWith(Voice value, $Res Function(Voice) _then) = _$VoiceCopyWithImpl;
@useResult
$Res call({
 String name, String shortName, String locale, String gender, String status, String displayName, String localName, String localeName, String wordsPerMinute, String sampleRateHertz, String voiceType, String suggestedCodec, String friendlyName, VoiceTag? voiceTag
});




}
/// @nodoc
class _$VoiceCopyWithImpl<$Res>
    implements $VoiceCopyWith<$Res> {
  _$VoiceCopyWithImpl(this._self, this._then);

  final Voice _self;
  final $Res Function(Voice) _then;

/// Create a copy of Voice
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? shortName = null,Object? locale = null,Object? gender = null,Object? status = null,Object? displayName = null,Object? localName = null,Object? localeName = null,Object? wordsPerMinute = null,Object? sampleRateHertz = null,Object? voiceType = null,Object? suggestedCodec = null,Object? friendlyName = null,Object? voiceTag = freezed,}) {
  return _then(Voice(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,shortName: null == shortName ? _self.shortName : shortName // ignore: cast_nullable_to_non_nullable
as String,locale: null == locale ? _self.locale : locale // ignore: cast_nullable_to_non_nullable
as String,gender: null == gender ? _self.gender : gender // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,localName: null == localName ? _self.localName : localName // ignore: cast_nullable_to_non_nullable
as String,localeName: null == localeName ? _self.localeName : localeName // ignore: cast_nullable_to_non_nullable
as String,wordsPerMinute: null == wordsPerMinute ? _self.wordsPerMinute : wordsPerMinute // ignore: cast_nullable_to_non_nullable
as String,sampleRateHertz: null == sampleRateHertz ? _self.sampleRateHertz : sampleRateHertz // ignore: cast_nullable_to_non_nullable
as String,voiceType: null == voiceType ? _self.voiceType : voiceType // ignore: cast_nullable_to_non_nullable
as String,suggestedCodec: null == suggestedCodec ? _self.suggestedCodec : suggestedCodec // ignore: cast_nullable_to_non_nullable
as String,friendlyName: null == friendlyName ? _self.friendlyName : friendlyName // ignore: cast_nullable_to_non_nullable
as String,voiceTag: freezed == voiceTag ? _self.voiceTag : voiceTag // ignore: cast_nullable_to_non_nullable
as VoiceTag?,
  ));
}

}


/// Adds pattern-matching-related methods to [Voice].
extension VoicePatterns on Voice {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({required TResult orElse(),}){
final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({required TResult orElse(),}) {final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  return null;

}
}

}

// dart format on
