// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'hid.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$HidEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HidEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'HidEvent()';
}


}

/// @nodoc
class $HidEventCopyWith<$Res>  {
$HidEventCopyWith(HidEvent _, $Res Function(HidEvent) __);
}


/// Adds pattern-matching-related methods to [HidEvent].
extension HidEventPatterns on HidEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( HidEvent_Waiting value)?  waiting,TResult Function( HidEvent_Asks value)?  asks,TResult Function( HidEvent_Connected value)?  connected,TResult Function( HidEvent_Failed value)?  failed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case HidEvent_Waiting() when waiting != null:
return waiting(_that);case HidEvent_Asks() when asks != null:
return asks(_that);case HidEvent_Connected() when connected != null:
return connected(_that);case HidEvent_Failed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( HidEvent_Waiting value)  waiting,required TResult Function( HidEvent_Asks value)  asks,required TResult Function( HidEvent_Connected value)  connected,required TResult Function( HidEvent_Failed value)  failed,}){
final _that = this;
switch (_that) {
case HidEvent_Waiting():
return waiting(_that);case HidEvent_Asks():
return asks(_that);case HidEvent_Connected():
return connected(_that);case HidEvent_Failed():
return failed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( HidEvent_Waiting value)?  waiting,TResult? Function( HidEvent_Asks value)?  asks,TResult? Function( HidEvent_Connected value)?  connected,TResult? Function( HidEvent_Failed value)?  failed,}){
final _that = this;
switch (_that) {
case HidEvent_Waiting() when waiting != null:
return waiting(_that);case HidEvent_Asks() when asks != null:
return asks(_that);case HidEvent_Connected() when connected != null:
return connected(_that);case HidEvent_Failed() when failed != null:
return failed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String name)?  waiting,TResult Function( String? code)?  asks,TResult Function( String name)?  connected,TResult Function( HidTrouble why,  String detail)?  failed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case HidEvent_Waiting() when waiting != null:
return waiting(_that.name);case HidEvent_Asks() when asks != null:
return asks(_that.code);case HidEvent_Connected() when connected != null:
return connected(_that.name);case HidEvent_Failed() when failed != null:
return failed(_that.why,_that.detail);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String name)  waiting,required TResult Function( String? code)  asks,required TResult Function( String name)  connected,required TResult Function( HidTrouble why,  String detail)  failed,}) {final _that = this;
switch (_that) {
case HidEvent_Waiting():
return waiting(_that.name);case HidEvent_Asks():
return asks(_that.code);case HidEvent_Connected():
return connected(_that.name);case HidEvent_Failed():
return failed(_that.why,_that.detail);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String name)?  waiting,TResult? Function( String? code)?  asks,TResult? Function( String name)?  connected,TResult? Function( HidTrouble why,  String detail)?  failed,}) {final _that = this;
switch (_that) {
case HidEvent_Waiting() when waiting != null:
return waiting(_that.name);case HidEvent_Asks() when asks != null:
return asks(_that.code);case HidEvent_Connected() when connected != null:
return connected(_that.name);case HidEvent_Failed() when failed != null:
return failed(_that.why,_that.detail);case _:
  return null;

}
}

}

/// @nodoc


class HidEvent_Waiting extends HidEvent {
  const HidEvent_Waiting({required this.name}): super._();
  

 final  String name;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HidEvent_WaitingCopyWith<HidEvent_Waiting> get copyWith => _$HidEvent_WaitingCopyWithImpl<HidEvent_Waiting>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HidEvent_Waiting&&(identical(other.name, name) || other.name == name));
}


@override
int get hashCode {
    return Object.hash(runtimeType,name);
}

@override
String toString() {
    return 'HidEvent.waiting(name: $name)';
}


}

/// @nodoc
abstract mixin class $HidEvent_WaitingCopyWith<$Res> implements $HidEventCopyWith<$Res> {
  factory $HidEvent_WaitingCopyWith(HidEvent_Waiting value, $Res Function(HidEvent_Waiting) _then) = _$HidEvent_WaitingCopyWithImpl;
@useResult
$Res call({
 String name
});




}
/// @nodoc
class _$HidEvent_WaitingCopyWithImpl<$Res>
    implements $HidEvent_WaitingCopyWith<$Res> {
  _$HidEvent_WaitingCopyWithImpl(this._self, this._then);

  final HidEvent_Waiting _self;
  final $Res Function(HidEvent_Waiting) _then;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? name = null,}) {
  return _then(HidEvent_Waiting(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class HidEvent_Asks extends HidEvent {
  const HidEvent_Asks({this.code}): super._();
  

 final  String? code;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HidEvent_AsksCopyWith<HidEvent_Asks> get copyWith => _$HidEvent_AsksCopyWithImpl<HidEvent_Asks>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HidEvent_Asks&&(identical(other.code, code) || other.code == code));
}


@override
int get hashCode {
    return Object.hash(runtimeType,code);
}

@override
String toString() {
    return 'HidEvent.asks(code: $code)';
}


}

/// @nodoc
abstract mixin class $HidEvent_AsksCopyWith<$Res> implements $HidEventCopyWith<$Res> {
  factory $HidEvent_AsksCopyWith(HidEvent_Asks value, $Res Function(HidEvent_Asks) _then) = _$HidEvent_AsksCopyWithImpl;
@useResult
$Res call({
 String? code
});




}
/// @nodoc
class _$HidEvent_AsksCopyWithImpl<$Res>
    implements $HidEvent_AsksCopyWith<$Res> {
  _$HidEvent_AsksCopyWithImpl(this._self, this._then);

  final HidEvent_Asks _self;
  final $Res Function(HidEvent_Asks) _then;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? code = freezed,}) {
  return _then(HidEvent_Asks(
code: freezed == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class HidEvent_Connected extends HidEvent {
  const HidEvent_Connected({required this.name}): super._();
  

 final  String name;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HidEvent_ConnectedCopyWith<HidEvent_Connected> get copyWith => _$HidEvent_ConnectedCopyWithImpl<HidEvent_Connected>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HidEvent_Connected&&(identical(other.name, name) || other.name == name));
}


@override
int get hashCode {
    return Object.hash(runtimeType,name);
}

@override
String toString() {
    return 'HidEvent.connected(name: $name)';
}


}

/// @nodoc
abstract mixin class $HidEvent_ConnectedCopyWith<$Res> implements $HidEventCopyWith<$Res> {
  factory $HidEvent_ConnectedCopyWith(HidEvent_Connected value, $Res Function(HidEvent_Connected) _then) = _$HidEvent_ConnectedCopyWithImpl;
@useResult
$Res call({
 String name
});




}
/// @nodoc
class _$HidEvent_ConnectedCopyWithImpl<$Res>
    implements $HidEvent_ConnectedCopyWith<$Res> {
  _$HidEvent_ConnectedCopyWithImpl(this._self, this._then);

  final HidEvent_Connected _self;
  final $Res Function(HidEvent_Connected) _then;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? name = null,}) {
  return _then(HidEvent_Connected(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class HidEvent_Failed extends HidEvent {
  const HidEvent_Failed({required this.why, required this.detail}): super._();
  

 final  HidTrouble why;
 final  String detail;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HidEvent_FailedCopyWith<HidEvent_Failed> get copyWith => _$HidEvent_FailedCopyWithImpl<HidEvent_Failed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is HidEvent_Failed&&(identical(other.why, why) || other.why == why)&&(identical(other.detail, detail) || other.detail == detail));
}


@override
int get hashCode {
    return Object.hash(runtimeType,why,detail);
}

@override
String toString() {
    return 'HidEvent.failed(why: $why, detail: $detail)';
}


}

/// @nodoc
abstract mixin class $HidEvent_FailedCopyWith<$Res> implements $HidEventCopyWith<$Res> {
  factory $HidEvent_FailedCopyWith(HidEvent_Failed value, $Res Function(HidEvent_Failed) _then) = _$HidEvent_FailedCopyWithImpl;
@useResult
$Res call({
 HidTrouble why, String detail
});




}
/// @nodoc
class _$HidEvent_FailedCopyWithImpl<$Res>
    implements $HidEvent_FailedCopyWith<$Res> {
  _$HidEvent_FailedCopyWithImpl(this._self, this._then);

  final HidEvent_Failed _self;
  final $Res Function(HidEvent_Failed) _then;

/// Create a copy of HidEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? why = null,Object? detail = null,}) {
  return _then(HidEvent_Failed(
why: null == why ? _self.why : why // ignore: cast_nullable_to_non_nullable
as HidTrouble,detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
