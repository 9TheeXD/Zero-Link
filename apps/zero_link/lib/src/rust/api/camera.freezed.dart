// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'camera.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CameraEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'CameraEvent()';
}


}

/// @nodoc
class $CameraEventCopyWith<$Res>  {
$CameraEventCopyWith(CameraEvent _, $Res Function(CameraEvent) __);
}


/// Adds pattern-matching-related methods to [CameraEvent].
extension CameraEventPatterns on CameraEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CameraEvent_View value)?  view,TResult Function( CameraEvent_Camera value)?  camera,TResult Function( CameraEvent_Microphone value)?  microphone,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CameraEvent_View() when view != null:
return view(_that);case CameraEvent_Camera() when camera != null:
return camera(_that);case CameraEvent_Microphone() when microphone != null:
return microphone(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CameraEvent_View value)  view,required TResult Function( CameraEvent_Camera value)  camera,required TResult Function( CameraEvent_Microphone value)  microphone,}){
final _that = this;
switch (_that) {
case CameraEvent_View():
return view(_that);case CameraEvent_Camera():
return camera(_that);case CameraEvent_Microphone():
return microphone(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CameraEvent_View value)?  view,TResult? Function( CameraEvent_Camera value)?  camera,TResult? Function( CameraEvent_Microphone value)?  microphone,}){
final _that = this;
switch (_that) {
case CameraEvent_View() when view != null:
return view(_that);case CameraEvent_Camera() when camera != null:
return camera(_that);case CameraEvent_Microphone() when microphone != null:
return microphone(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( ViewEvent event)?  view,TResult Function( String error)?  camera,TResult Function( String error)?  microphone,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CameraEvent_View() when view != null:
return view(_that.event);case CameraEvent_Camera() when camera != null:
return camera(_that.error);case CameraEvent_Microphone() when microphone != null:
return microphone(_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( ViewEvent event)  view,required TResult Function( String error)  camera,required TResult Function( String error)  microphone,}) {final _that = this;
switch (_that) {
case CameraEvent_View():
return view(_that.event);case CameraEvent_Camera():
return camera(_that.error);case CameraEvent_Microphone():
return microphone(_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( ViewEvent event)?  view,TResult? Function( String error)?  camera,TResult? Function( String error)?  microphone,}) {final _that = this;
switch (_that) {
case CameraEvent_View() when view != null:
return view(_that.event);case CameraEvent_Camera() when camera != null:
return camera(_that.error);case CameraEvent_Microphone() when microphone != null:
return microphone(_that.error);case _:
  return null;

}
}

}

/// @nodoc


class CameraEvent_View extends CameraEvent {
  const CameraEvent_View({required this.event}): super._();
  

 final  ViewEvent event;

/// Create a copy of CameraEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraEvent_ViewCopyWith<CameraEvent_View> get copyWith => _$CameraEvent_ViewCopyWithImpl<CameraEvent_View>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraEvent_View&&(identical(other.event, event) || other.event == event));
}


@override
int get hashCode {
    return Object.hash(runtimeType,event);
}

@override
String toString() {
    return 'CameraEvent.view(event: $event)';
}


}

/// @nodoc
abstract mixin class $CameraEvent_ViewCopyWith<$Res> implements $CameraEventCopyWith<$Res> {
  factory $CameraEvent_ViewCopyWith(CameraEvent_View value, $Res Function(CameraEvent_View) _then) = _$CameraEvent_ViewCopyWithImpl;
@useResult
$Res call({
 ViewEvent event
});


$ViewEventCopyWith<$Res> get event;

}
/// @nodoc
class _$CameraEvent_ViewCopyWithImpl<$Res>
    implements $CameraEvent_ViewCopyWith<$Res> {
  _$CameraEvent_ViewCopyWithImpl(this._self, this._then);

  final CameraEvent_View _self;
  final $Res Function(CameraEvent_View) _then;

/// Create a copy of CameraEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? event = null,}) {
  return _then(CameraEvent_View(
event: null == event ? _self.event : event // ignore: cast_nullable_to_non_nullable
as ViewEvent,
  ));
}

/// Create a copy of CameraEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ViewEventCopyWith<$Res> get event {
  
  return $ViewEventCopyWith<$Res>(_self.event, (value) {
    return _then(_self.copyWith(event: value));
  });
}
}

/// @nodoc


class CameraEvent_Camera extends CameraEvent {
  const CameraEvent_Camera({required this.error}): super._();
  

 final  String error;

/// Create a copy of CameraEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraEvent_CameraCopyWith<CameraEvent_Camera> get copyWith => _$CameraEvent_CameraCopyWithImpl<CameraEvent_Camera>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraEvent_Camera&&(identical(other.error, error) || other.error == error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,error);
}

@override
String toString() {
    return 'CameraEvent.camera(error: $error)';
}


}

/// @nodoc
abstract mixin class $CameraEvent_CameraCopyWith<$Res> implements $CameraEventCopyWith<$Res> {
  factory $CameraEvent_CameraCopyWith(CameraEvent_Camera value, $Res Function(CameraEvent_Camera) _then) = _$CameraEvent_CameraCopyWithImpl;
@useResult
$Res call({
 String error
});




}
/// @nodoc
class _$CameraEvent_CameraCopyWithImpl<$Res>
    implements $CameraEvent_CameraCopyWith<$Res> {
  _$CameraEvent_CameraCopyWithImpl(this._self, this._then);

  final CameraEvent_Camera _self;
  final $Res Function(CameraEvent_Camera) _then;

/// Create a copy of CameraEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? error = null,}) {
  return _then(CameraEvent_Camera(
error: null == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CameraEvent_Microphone extends CameraEvent {
  const CameraEvent_Microphone({required this.error}): super._();
  

 final  String error;

/// Create a copy of CameraEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CameraEvent_MicrophoneCopyWith<CameraEvent_Microphone> get copyWith => _$CameraEvent_MicrophoneCopyWithImpl<CameraEvent_Microphone>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is CameraEvent_Microphone&&(identical(other.error, error) || other.error == error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,error);
}

@override
String toString() {
    return 'CameraEvent.microphone(error: $error)';
}


}

/// @nodoc
abstract mixin class $CameraEvent_MicrophoneCopyWith<$Res> implements $CameraEventCopyWith<$Res> {
  factory $CameraEvent_MicrophoneCopyWith(CameraEvent_Microphone value, $Res Function(CameraEvent_Microphone) _then) = _$CameraEvent_MicrophoneCopyWithImpl;
@useResult
$Res call({
 String error
});




}
/// @nodoc
class _$CameraEvent_MicrophoneCopyWithImpl<$Res>
    implements $CameraEvent_MicrophoneCopyWith<$Res> {
  _$CameraEvent_MicrophoneCopyWithImpl(this._self, this._then);

  final CameraEvent_Microphone _self;
  final $Res Function(CameraEvent_Microphone) _then;

/// Create a copy of CameraEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? error = null,}) {
  return _then(CameraEvent_Microphone(
error: null == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
