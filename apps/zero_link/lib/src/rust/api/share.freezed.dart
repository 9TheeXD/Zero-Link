// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'share.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ShareEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ShareEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ShareEvent()';
}


}

/// @nodoc
class $ShareEventCopyWith<$Res>  {
$ShareEventCopyWith(ShareEvent _, $Res Function(ShareEvent) __);
}


/// Adds pattern-matching-related methods to [ShareEvent].
extension ShareEventPatterns on ShareEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ShareEvent_Transfer value)?  transfer,TResult Function( ShareEvent_Text value)?  text,TResult Function( ShareEvent_Picture value)?  picture,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ShareEvent_Transfer() when transfer != null:
return transfer(_that);case ShareEvent_Text() when text != null:
return text(_that);case ShareEvent_Picture() when picture != null:
return picture(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ShareEvent_Transfer value)  transfer,required TResult Function( ShareEvent_Text value)  text,required TResult Function( ShareEvent_Picture value)  picture,}){
final _that = this;
switch (_that) {
case ShareEvent_Transfer():
return transfer(_that);case ShareEvent_Text():
return text(_that);case ShareEvent_Picture():
return picture(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ShareEvent_Transfer value)?  transfer,TResult? Function( ShareEvent_Text value)?  text,TResult? Function( ShareEvent_Picture value)?  picture,}){
final _that = this;
switch (_that) {
case ShareEvent_Transfer() when transfer != null:
return transfer(_that);case ShareEvent_Text() when text != null:
return text(_that);case ShareEvent_Picture() when picture != null:
return picture(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( TransferInfo transfer)?  transfer,TResult Function( String fingerprint,  String text)?  text,TResult Function( String fingerprint,  Uint8List png)?  picture,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ShareEvent_Transfer() when transfer != null:
return transfer(_that.transfer);case ShareEvent_Text() when text != null:
return text(_that.fingerprint,_that.text);case ShareEvent_Picture() when picture != null:
return picture(_that.fingerprint,_that.png);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( TransferInfo transfer)  transfer,required TResult Function( String fingerprint,  String text)  text,required TResult Function( String fingerprint,  Uint8List png)  picture,}) {final _that = this;
switch (_that) {
case ShareEvent_Transfer():
return transfer(_that.transfer);case ShareEvent_Text():
return text(_that.fingerprint,_that.text);case ShareEvent_Picture():
return picture(_that.fingerprint,_that.png);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( TransferInfo transfer)?  transfer,TResult? Function( String fingerprint,  String text)?  text,TResult? Function( String fingerprint,  Uint8List png)?  picture,}) {final _that = this;
switch (_that) {
case ShareEvent_Transfer() when transfer != null:
return transfer(_that.transfer);case ShareEvent_Text() when text != null:
return text(_that.fingerprint,_that.text);case ShareEvent_Picture() when picture != null:
return picture(_that.fingerprint,_that.png);case _:
  return null;

}
}

}

/// @nodoc


class ShareEvent_Transfer extends ShareEvent {
  const ShareEvent_Transfer({required this.transfer}): super._();
  

 final  TransferInfo transfer;

/// Create a copy of ShareEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ShareEvent_TransferCopyWith<ShareEvent_Transfer> get copyWith => _$ShareEvent_TransferCopyWithImpl<ShareEvent_Transfer>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ShareEvent_Transfer&&(identical(other.transfer, transfer) || other.transfer == transfer));
}


@override
int get hashCode {
    return Object.hash(runtimeType,transfer);
}

@override
String toString() {
    return 'ShareEvent.transfer(transfer: $transfer)';
}


}

/// @nodoc
abstract mixin class $ShareEvent_TransferCopyWith<$Res> implements $ShareEventCopyWith<$Res> {
  factory $ShareEvent_TransferCopyWith(ShareEvent_Transfer value, $Res Function(ShareEvent_Transfer) _then) = _$ShareEvent_TransferCopyWithImpl;
@useResult
$Res call({
 TransferInfo transfer
});




}
/// @nodoc
class _$ShareEvent_TransferCopyWithImpl<$Res>
    implements $ShareEvent_TransferCopyWith<$Res> {
  _$ShareEvent_TransferCopyWithImpl(this._self, this._then);

  final ShareEvent_Transfer _self;
  final $Res Function(ShareEvent_Transfer) _then;

/// Create a copy of ShareEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? transfer = null,}) {
  return _then(ShareEvent_Transfer(
transfer: null == transfer ? _self.transfer : transfer // ignore: cast_nullable_to_non_nullable
as TransferInfo,
  ));
}


}

/// @nodoc


class ShareEvent_Text extends ShareEvent {
  const ShareEvent_Text({required this.fingerprint, required this.text}): super._();
  

 final  String fingerprint;
 final  String text;

/// Create a copy of ShareEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ShareEvent_TextCopyWith<ShareEvent_Text> get copyWith => _$ShareEvent_TextCopyWithImpl<ShareEvent_Text>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ShareEvent_Text&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint)&&(identical(other.text, text) || other.text == text));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint,text);
}

@override
String toString() {
    return 'ShareEvent.text(fingerprint: $fingerprint, text: $text)';
}


}

/// @nodoc
abstract mixin class $ShareEvent_TextCopyWith<$Res> implements $ShareEventCopyWith<$Res> {
  factory $ShareEvent_TextCopyWith(ShareEvent_Text value, $Res Function(ShareEvent_Text) _then) = _$ShareEvent_TextCopyWithImpl;
@useResult
$Res call({
 String fingerprint, String text
});




}
/// @nodoc
class _$ShareEvent_TextCopyWithImpl<$Res>
    implements $ShareEvent_TextCopyWith<$Res> {
  _$ShareEvent_TextCopyWithImpl(this._self, this._then);

  final ShareEvent_Text _self;
  final $Res Function(ShareEvent_Text) _then;

/// Create a copy of ShareEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,Object? text = null,}) {
  return _then(ShareEvent_Text(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class ShareEvent_Picture extends ShareEvent {
  const ShareEvent_Picture({required this.fingerprint, required this.png}): super._();
  

 final  String fingerprint;
 final  Uint8List png;

/// Create a copy of ShareEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ShareEvent_PictureCopyWith<ShareEvent_Picture> get copyWith => _$ShareEvent_PictureCopyWithImpl<ShareEvent_Picture>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ShareEvent_Picture&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint)&&const DeepCollectionEquality().equals(other.png, png));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint,const DeepCollectionEquality().hash(png));
}

@override
String toString() {
    return 'ShareEvent.picture(fingerprint: $fingerprint, png: $png)';
}


}

/// @nodoc
abstract mixin class $ShareEvent_PictureCopyWith<$Res> implements $ShareEventCopyWith<$Res> {
  factory $ShareEvent_PictureCopyWith(ShareEvent_Picture value, $Res Function(ShareEvent_Picture) _then) = _$ShareEvent_PictureCopyWithImpl;
@useResult
$Res call({
 String fingerprint, Uint8List png
});




}
/// @nodoc
class _$ShareEvent_PictureCopyWithImpl<$Res>
    implements $ShareEvent_PictureCopyWith<$Res> {
  _$ShareEvent_PictureCopyWithImpl(this._self, this._then);

  final ShareEvent_Picture _self;
  final $Res Function(ShareEvent_Picture) _then;

/// Create a copy of ShareEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,Object? png = null,}) {
  return _then(ShareEvent_Picture(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,png: null == png ? _self.png : png // ignore: cast_nullable_to_non_nullable
as Uint8List,
  ));
}


}

// dart format on
