// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'screen.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ViewEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ViewEvent()';
}


}

/// @nodoc
class $ViewEventCopyWith<$Res>  {
$ViewEventCopyWith(ViewEvent _, $Res Function(ViewEvent) __);
}


/// Adds pattern-matching-related methods to [ViewEvent].
extension ViewEventPatterns on ViewEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ViewEvent_Displays value)?  displays,TResult Function( ViewEvent_Resized value)?  resized,TResult Function( ViewEvent_Cursor value)?  cursor,TResult Function( ViewEvent_Stats value)?  stats,TResult Function( ViewEvent_InputBlocked value)?  inputBlocked,TResult Function( ViewEvent_Protected value)?  protected,TResult Function( ViewEvent_Rumble value)?  rumble,TResult Function( ViewEvent_NoController value)?  noController,TResult Function( ViewEvent_Ended value)?  ended,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ViewEvent_Displays() when displays != null:
return displays(_that);case ViewEvent_Resized() when resized != null:
return resized(_that);case ViewEvent_Cursor() when cursor != null:
return cursor(_that);case ViewEvent_Stats() when stats != null:
return stats(_that);case ViewEvent_InputBlocked() when inputBlocked != null:
return inputBlocked(_that);case ViewEvent_Protected() when protected != null:
return protected(_that);case ViewEvent_Rumble() when rumble != null:
return rumble(_that);case ViewEvent_NoController() when noController != null:
return noController(_that);case ViewEvent_Ended() when ended != null:
return ended(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ViewEvent_Displays value)  displays,required TResult Function( ViewEvent_Resized value)  resized,required TResult Function( ViewEvent_Cursor value)  cursor,required TResult Function( ViewEvent_Stats value)  stats,required TResult Function( ViewEvent_InputBlocked value)  inputBlocked,required TResult Function( ViewEvent_Protected value)  protected,required TResult Function( ViewEvent_Rumble value)  rumble,required TResult Function( ViewEvent_NoController value)  noController,required TResult Function( ViewEvent_Ended value)  ended,}){
final _that = this;
switch (_that) {
case ViewEvent_Displays():
return displays(_that);case ViewEvent_Resized():
return resized(_that);case ViewEvent_Cursor():
return cursor(_that);case ViewEvent_Stats():
return stats(_that);case ViewEvent_InputBlocked():
return inputBlocked(_that);case ViewEvent_Protected():
return protected(_that);case ViewEvent_Rumble():
return rumble(_that);case ViewEvent_NoController():
return noController(_that);case ViewEvent_Ended():
return ended(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ViewEvent_Displays value)?  displays,TResult? Function( ViewEvent_Resized value)?  resized,TResult? Function( ViewEvent_Cursor value)?  cursor,TResult? Function( ViewEvent_Stats value)?  stats,TResult? Function( ViewEvent_InputBlocked value)?  inputBlocked,TResult? Function( ViewEvent_Protected value)?  protected,TResult? Function( ViewEvent_Rumble value)?  rumble,TResult? Function( ViewEvent_NoController value)?  noController,TResult? Function( ViewEvent_Ended value)?  ended,}){
final _that = this;
switch (_that) {
case ViewEvent_Displays() when displays != null:
return displays(_that);case ViewEvent_Resized() when resized != null:
return resized(_that);case ViewEvent_Cursor() when cursor != null:
return cursor(_that);case ViewEvent_Stats() when stats != null:
return stats(_that);case ViewEvent_InputBlocked() when inputBlocked != null:
return inputBlocked(_that);case ViewEvent_Protected() when protected != null:
return protected(_that);case ViewEvent_Rumble() when rumble != null:
return rumble(_that);case ViewEvent_NoController() when noController != null:
return noController(_that);case ViewEvent_Ended() when ended != null:
return ended(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( List<ViewDisplay> displays)?  displays,TResult Function( int width,  int height)?  resized,TResult Function( int x,  int y,  bool visible,  CursorImage? image)?  cursor,TResult Function( double fps,  int bitsPerSecond,  int transferMicros,  int decodeMicros,  bool hevc,  int worstRoundTripMicros,  double? soundLost)?  stats,TResult Function()?  inputBlocked,TResult Function( int number)?  protected,TResult Function( int pad,  int heavy,  int light)?  rumble,TResult Function()?  noController,TResult Function( ViewEnd reason,  String detail)?  ended,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ViewEvent_Displays() when displays != null:
return displays(_that.displays);case ViewEvent_Resized() when resized != null:
return resized(_that.width,_that.height);case ViewEvent_Cursor() when cursor != null:
return cursor(_that.x,_that.y,_that.visible,_that.image);case ViewEvent_Stats() when stats != null:
return stats(_that.fps,_that.bitsPerSecond,_that.transferMicros,_that.decodeMicros,_that.hevc,_that.worstRoundTripMicros,_that.soundLost);case ViewEvent_InputBlocked() when inputBlocked != null:
return inputBlocked();case ViewEvent_Protected() when protected != null:
return protected(_that.number);case ViewEvent_Rumble() when rumble != null:
return rumble(_that.pad,_that.heavy,_that.light);case ViewEvent_NoController() when noController != null:
return noController();case ViewEvent_Ended() when ended != null:
return ended(_that.reason,_that.detail);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( List<ViewDisplay> displays)  displays,required TResult Function( int width,  int height)  resized,required TResult Function( int x,  int y,  bool visible,  CursorImage? image)  cursor,required TResult Function( double fps,  int bitsPerSecond,  int transferMicros,  int decodeMicros,  bool hevc,  int worstRoundTripMicros,  double? soundLost)  stats,required TResult Function()  inputBlocked,required TResult Function( int number)  protected,required TResult Function( int pad,  int heavy,  int light)  rumble,required TResult Function()  noController,required TResult Function( ViewEnd reason,  String detail)  ended,}) {final _that = this;
switch (_that) {
case ViewEvent_Displays():
return displays(_that.displays);case ViewEvent_Resized():
return resized(_that.width,_that.height);case ViewEvent_Cursor():
return cursor(_that.x,_that.y,_that.visible,_that.image);case ViewEvent_Stats():
return stats(_that.fps,_that.bitsPerSecond,_that.transferMicros,_that.decodeMicros,_that.hevc,_that.worstRoundTripMicros,_that.soundLost);case ViewEvent_InputBlocked():
return inputBlocked();case ViewEvent_Protected():
return protected(_that.number);case ViewEvent_Rumble():
return rumble(_that.pad,_that.heavy,_that.light);case ViewEvent_NoController():
return noController();case ViewEvent_Ended():
return ended(_that.reason,_that.detail);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( List<ViewDisplay> displays)?  displays,TResult? Function( int width,  int height)?  resized,TResult? Function( int x,  int y,  bool visible,  CursorImage? image)?  cursor,TResult? Function( double fps,  int bitsPerSecond,  int transferMicros,  int decodeMicros,  bool hevc,  int worstRoundTripMicros,  double? soundLost)?  stats,TResult? Function()?  inputBlocked,TResult? Function( int number)?  protected,TResult? Function( int pad,  int heavy,  int light)?  rumble,TResult? Function()?  noController,TResult? Function( ViewEnd reason,  String detail)?  ended,}) {final _that = this;
switch (_that) {
case ViewEvent_Displays() when displays != null:
return displays(_that.displays);case ViewEvent_Resized() when resized != null:
return resized(_that.width,_that.height);case ViewEvent_Cursor() when cursor != null:
return cursor(_that.x,_that.y,_that.visible,_that.image);case ViewEvent_Stats() when stats != null:
return stats(_that.fps,_that.bitsPerSecond,_that.transferMicros,_that.decodeMicros,_that.hevc,_that.worstRoundTripMicros,_that.soundLost);case ViewEvent_InputBlocked() when inputBlocked != null:
return inputBlocked();case ViewEvent_Protected() when protected != null:
return protected(_that.number);case ViewEvent_Rumble() when rumble != null:
return rumble(_that.pad,_that.heavy,_that.light);case ViewEvent_NoController() when noController != null:
return noController();case ViewEvent_Ended() when ended != null:
return ended(_that.reason,_that.detail);case _:
  return null;

}
}

}

/// @nodoc


class ViewEvent_Displays extends ViewEvent {
  const ViewEvent_Displays({required  List<ViewDisplay> displays}): _displays = displays,super._();
  

 final  List<ViewDisplay> _displays;
 List<ViewDisplay> get displays {
  if (_displays is EqualUnmodifiableListView) return _displays;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_displays);
}


/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewEvent_DisplaysCopyWith<ViewEvent_Displays> get copyWith => _$ViewEvent_DisplaysCopyWithImpl<ViewEvent_Displays>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_Displays&&const DeepCollectionEquality().equals(other.displays, _displays));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_displays));
}

@override
String toString() {
    return 'ViewEvent.displays(displays: $displays)';
}


}

/// @nodoc
abstract mixin class $ViewEvent_DisplaysCopyWith<$Res> implements $ViewEventCopyWith<$Res> {
  factory $ViewEvent_DisplaysCopyWith(ViewEvent_Displays value, $Res Function(ViewEvent_Displays) _then) = _$ViewEvent_DisplaysCopyWithImpl;
@useResult
$Res call({
 List<ViewDisplay> displays
});




}
/// @nodoc
class _$ViewEvent_DisplaysCopyWithImpl<$Res>
    implements $ViewEvent_DisplaysCopyWith<$Res> {
  _$ViewEvent_DisplaysCopyWithImpl(this._self, this._then);

  final ViewEvent_Displays _self;
  final $Res Function(ViewEvent_Displays) _then;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? displays = null,}) {
  return _then(ViewEvent_Displays(
displays: null == displays ? _self._displays : displays // ignore: cast_nullable_to_non_nullable
as List<ViewDisplay>,
  ));
}


}

/// @nodoc


class ViewEvent_Resized extends ViewEvent {
  const ViewEvent_Resized({required this.width, required this.height}): super._();
  

 final  int width;
 final  int height;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewEvent_ResizedCopyWith<ViewEvent_Resized> get copyWith => _$ViewEvent_ResizedCopyWithImpl<ViewEvent_Resized>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_Resized&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height));
}


@override
int get hashCode {
    return Object.hash(runtimeType,width,height);
}

@override
String toString() {
    return 'ViewEvent.resized(width: $width, height: $height)';
}


}

/// @nodoc
abstract mixin class $ViewEvent_ResizedCopyWith<$Res> implements $ViewEventCopyWith<$Res> {
  factory $ViewEvent_ResizedCopyWith(ViewEvent_Resized value, $Res Function(ViewEvent_Resized) _then) = _$ViewEvent_ResizedCopyWithImpl;
@useResult
$Res call({
 int width, int height
});




}
/// @nodoc
class _$ViewEvent_ResizedCopyWithImpl<$Res>
    implements $ViewEvent_ResizedCopyWith<$Res> {
  _$ViewEvent_ResizedCopyWithImpl(this._self, this._then);

  final ViewEvent_Resized _self;
  final $Res Function(ViewEvent_Resized) _then;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? width = null,Object? height = null,}) {
  return _then(ViewEvent_Resized(
width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class ViewEvent_Cursor extends ViewEvent {
  const ViewEvent_Cursor({required this.x, required this.y, required this.visible, this.image}): super._();
  

 final  int x;
 final  int y;
 final  bool visible;
/// None while it stays the same.
 final  CursorImage? image;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewEvent_CursorCopyWith<ViewEvent_Cursor> get copyWith => _$ViewEvent_CursorCopyWithImpl<ViewEvent_Cursor>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_Cursor&&(identical(other.x, x) || other.x == x)&&(identical(other.y, y) || other.y == y)&&(identical(other.visible, visible) || other.visible == visible)&&(identical(other.image, image) || other.image == image));
}


@override
int get hashCode {
    return Object.hash(runtimeType,x,y,visible,image);
}

@override
String toString() {
    return 'ViewEvent.cursor(x: $x, y: $y, visible: $visible, image: $image)';
}


}

/// @nodoc
abstract mixin class $ViewEvent_CursorCopyWith<$Res> implements $ViewEventCopyWith<$Res> {
  factory $ViewEvent_CursorCopyWith(ViewEvent_Cursor value, $Res Function(ViewEvent_Cursor) _then) = _$ViewEvent_CursorCopyWithImpl;
@useResult
$Res call({
 int x, int y, bool visible, CursorImage? image
});




}
/// @nodoc
class _$ViewEvent_CursorCopyWithImpl<$Res>
    implements $ViewEvent_CursorCopyWith<$Res> {
  _$ViewEvent_CursorCopyWithImpl(this._self, this._then);

  final ViewEvent_Cursor _self;
  final $Res Function(ViewEvent_Cursor) _then;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? x = null,Object? y = null,Object? visible = null,Object? image = freezed,}) {
  return _then(ViewEvent_Cursor(
x: null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as int,y: null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as int,visible: null == visible ? _self.visible : visible // ignore: cast_nullable_to_non_nullable
as bool,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as CursorImage?,
  ));
}


}

/// @nodoc


class ViewEvent_Stats extends ViewEvent {
  const ViewEvent_Stats({required this.fps, required this.bitsPerSecond, required this.transferMicros, required this.decodeMicros, required this.hevc, required this.worstRoundTripMicros, this.soundLost}): super._();
  

 final  double fps;
 final  int bitsPerSecond;
/// From the first byte of a frame to its last. Half of the round trip comes on top.
 final  int transferMicros;
 final  int decodeMicros;
/// Otherwise H.264.
 final  bool hevc;
/// The longest round trip of that second.
 final  int worstRoundTripMicros;
/// 0 to 1. None while no sound comes.
 final  double? soundLost;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewEvent_StatsCopyWith<ViewEvent_Stats> get copyWith => _$ViewEvent_StatsCopyWithImpl<ViewEvent_Stats>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_Stats&&(identical(other.fps, fps) || other.fps == fps)&&(identical(other.bitsPerSecond, bitsPerSecond) || other.bitsPerSecond == bitsPerSecond)&&(identical(other.transferMicros, transferMicros) || other.transferMicros == transferMicros)&&(identical(other.decodeMicros, decodeMicros) || other.decodeMicros == decodeMicros)&&(identical(other.hevc, hevc) || other.hevc == hevc)&&(identical(other.worstRoundTripMicros, worstRoundTripMicros) || other.worstRoundTripMicros == worstRoundTripMicros)&&(identical(other.soundLost, soundLost) || other.soundLost == soundLost));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fps,bitsPerSecond,transferMicros,decodeMicros,hevc,worstRoundTripMicros,soundLost);
}

@override
String toString() {
    return 'ViewEvent.stats(fps: $fps, bitsPerSecond: $bitsPerSecond, transferMicros: $transferMicros, decodeMicros: $decodeMicros, hevc: $hevc, worstRoundTripMicros: $worstRoundTripMicros, soundLost: $soundLost)';
}


}

/// @nodoc
abstract mixin class $ViewEvent_StatsCopyWith<$Res> implements $ViewEventCopyWith<$Res> {
  factory $ViewEvent_StatsCopyWith(ViewEvent_Stats value, $Res Function(ViewEvent_Stats) _then) = _$ViewEvent_StatsCopyWithImpl;
@useResult
$Res call({
 double fps, int bitsPerSecond, int transferMicros, int decodeMicros, bool hevc, int worstRoundTripMicros, double? soundLost
});




}
/// @nodoc
class _$ViewEvent_StatsCopyWithImpl<$Res>
    implements $ViewEvent_StatsCopyWith<$Res> {
  _$ViewEvent_StatsCopyWithImpl(this._self, this._then);

  final ViewEvent_Stats _self;
  final $Res Function(ViewEvent_Stats) _then;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fps = null,Object? bitsPerSecond = null,Object? transferMicros = null,Object? decodeMicros = null,Object? hevc = null,Object? worstRoundTripMicros = null,Object? soundLost = freezed,}) {
  return _then(ViewEvent_Stats(
fps: null == fps ? _self.fps : fps // ignore: cast_nullable_to_non_nullable
as double,bitsPerSecond: null == bitsPerSecond ? _self.bitsPerSecond : bitsPerSecond // ignore: cast_nullable_to_non_nullable
as int,transferMicros: null == transferMicros ? _self.transferMicros : transferMicros // ignore: cast_nullable_to_non_nullable
as int,decodeMicros: null == decodeMicros ? _self.decodeMicros : decodeMicros // ignore: cast_nullable_to_non_nullable
as int,hevc: null == hevc ? _self.hevc : hevc // ignore: cast_nullable_to_non_nullable
as bool,worstRoundTripMicros: null == worstRoundTripMicros ? _self.worstRoundTripMicros : worstRoundTripMicros // ignore: cast_nullable_to_non_nullable
as int,soundLost: freezed == soundLost ? _self.soundLost : soundLost // ignore: cast_nullable_to_non_nullable
as double?,
  ));
}


}

/// @nodoc


class ViewEvent_InputBlocked extends ViewEvent {
  const ViewEvent_InputBlocked(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_InputBlocked);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ViewEvent.inputBlocked()';
}


}




/// @nodoc


class ViewEvent_Protected extends ViewEvent {
  const ViewEvent_Protected({required this.number}): super._();
  

 final  int number;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewEvent_ProtectedCopyWith<ViewEvent_Protected> get copyWith => _$ViewEvent_ProtectedCopyWithImpl<ViewEvent_Protected>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_Protected&&(identical(other.number, number) || other.number == number));
}


@override
int get hashCode {
    return Object.hash(runtimeType,number);
}

@override
String toString() {
    return 'ViewEvent.protected(number: $number)';
}


}

/// @nodoc
abstract mixin class $ViewEvent_ProtectedCopyWith<$Res> implements $ViewEventCopyWith<$Res> {
  factory $ViewEvent_ProtectedCopyWith(ViewEvent_Protected value, $Res Function(ViewEvent_Protected) _then) = _$ViewEvent_ProtectedCopyWithImpl;
@useResult
$Res call({
 int number
});




}
/// @nodoc
class _$ViewEvent_ProtectedCopyWithImpl<$Res>
    implements $ViewEvent_ProtectedCopyWith<$Res> {
  _$ViewEvent_ProtectedCopyWithImpl(this._self, this._then);

  final ViewEvent_Protected _self;
  final $Res Function(ViewEvent_Protected) _then;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? number = null,}) {
  return _then(ViewEvent_Protected(
number: null == number ? _self.number : number // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class ViewEvent_Rumble extends ViewEvent {
  const ViewEvent_Rumble({required this.pad, required this.heavy, required this.light}): super._();
  

 final  int pad;
 final  int heavy;
 final  int light;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewEvent_RumbleCopyWith<ViewEvent_Rumble> get copyWith => _$ViewEvent_RumbleCopyWithImpl<ViewEvent_Rumble>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_Rumble&&(identical(other.pad, pad) || other.pad == pad)&&(identical(other.heavy, heavy) || other.heavy == heavy)&&(identical(other.light, light) || other.light == light));
}


@override
int get hashCode {
    return Object.hash(runtimeType,pad,heavy,light);
}

@override
String toString() {
    return 'ViewEvent.rumble(pad: $pad, heavy: $heavy, light: $light)';
}


}

/// @nodoc
abstract mixin class $ViewEvent_RumbleCopyWith<$Res> implements $ViewEventCopyWith<$Res> {
  factory $ViewEvent_RumbleCopyWith(ViewEvent_Rumble value, $Res Function(ViewEvent_Rumble) _then) = _$ViewEvent_RumbleCopyWithImpl;
@useResult
$Res call({
 int pad, int heavy, int light
});




}
/// @nodoc
class _$ViewEvent_RumbleCopyWithImpl<$Res>
    implements $ViewEvent_RumbleCopyWith<$Res> {
  _$ViewEvent_RumbleCopyWithImpl(this._self, this._then);

  final ViewEvent_Rumble _self;
  final $Res Function(ViewEvent_Rumble) _then;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? pad = null,Object? heavy = null,Object? light = null,}) {
  return _then(ViewEvent_Rumble(
pad: null == pad ? _self.pad : pad // ignore: cast_nullable_to_non_nullable
as int,heavy: null == heavy ? _self.heavy : heavy // ignore: cast_nullable_to_non_nullable
as int,light: null == light ? _self.light : light // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class ViewEvent_NoController extends ViewEvent {
  const ViewEvent_NoController(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_NoController);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ViewEvent.noController()';
}


}




/// @nodoc


class ViewEvent_Ended extends ViewEvent {
  const ViewEvent_Ended({required this.reason, required this.detail}): super._();
  

 final  ViewEnd reason;
 final  String detail;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewEvent_EndedCopyWith<ViewEvent_Ended> get copyWith => _$ViewEvent_EndedCopyWithImpl<ViewEvent_Ended>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewEvent_Ended&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.detail, detail) || other.detail == detail));
}


@override
int get hashCode {
    return Object.hash(runtimeType,reason,detail);
}

@override
String toString() {
    return 'ViewEvent.ended(reason: $reason, detail: $detail)';
}


}

/// @nodoc
abstract mixin class $ViewEvent_EndedCopyWith<$Res> implements $ViewEventCopyWith<$Res> {
  factory $ViewEvent_EndedCopyWith(ViewEvent_Ended value, $Res Function(ViewEvent_Ended) _then) = _$ViewEvent_EndedCopyWithImpl;
@useResult
$Res call({
 ViewEnd reason, String detail
});




}
/// @nodoc
class _$ViewEvent_EndedCopyWithImpl<$Res>
    implements $ViewEvent_EndedCopyWith<$Res> {
  _$ViewEvent_EndedCopyWithImpl(this._self, this._then);

  final ViewEvent_Ended _self;
  final $Res Function(ViewEvent_Ended) _then;

/// Create a copy of ViewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? reason = null,Object? detail = null,}) {
  return _then(ViewEvent_Ended(
reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as ViewEnd,detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$ViewInput {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ViewInput()';
}


}

/// @nodoc
class $ViewInputCopyWith<$Res>  {
$ViewInputCopyWith(ViewInput _, $Res Function(ViewInput) __);
}


/// Adds pattern-matching-related methods to [ViewInput].
extension ViewInputPatterns on ViewInput {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ViewInput_Move value)?  move,TResult Function( ViewInput_MoveTo value)?  moveTo,TResult Function( ViewInput_Button value)?  button,TResult Function( ViewInput_Scroll value)?  scroll,TResult Function( ViewInput_Key value)?  key,TResult Function( ViewInput_Text value)?  text,TResult Function( ViewInput_ReleaseAll value)?  releaseAll,TResult Function( ViewInput_Touch value)?  touch,TResult Function( ViewInput_Pen value)?  pen,TResult Function( ViewInput_Pad value)?  pad,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ViewInput_Move() when move != null:
return move(_that);case ViewInput_MoveTo() when moveTo != null:
return moveTo(_that);case ViewInput_Button() when button != null:
return button(_that);case ViewInput_Scroll() when scroll != null:
return scroll(_that);case ViewInput_Key() when key != null:
return key(_that);case ViewInput_Text() when text != null:
return text(_that);case ViewInput_ReleaseAll() when releaseAll != null:
return releaseAll(_that);case ViewInput_Touch() when touch != null:
return touch(_that);case ViewInput_Pen() when pen != null:
return pen(_that);case ViewInput_Pad() when pad != null:
return pad(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ViewInput_Move value)  move,required TResult Function( ViewInput_MoveTo value)  moveTo,required TResult Function( ViewInput_Button value)  button,required TResult Function( ViewInput_Scroll value)  scroll,required TResult Function( ViewInput_Key value)  key,required TResult Function( ViewInput_Text value)  text,required TResult Function( ViewInput_ReleaseAll value)  releaseAll,required TResult Function( ViewInput_Touch value)  touch,required TResult Function( ViewInput_Pen value)  pen,required TResult Function( ViewInput_Pad value)  pad,}){
final _that = this;
switch (_that) {
case ViewInput_Move():
return move(_that);case ViewInput_MoveTo():
return moveTo(_that);case ViewInput_Button():
return button(_that);case ViewInput_Scroll():
return scroll(_that);case ViewInput_Key():
return key(_that);case ViewInput_Text():
return text(_that);case ViewInput_ReleaseAll():
return releaseAll(_that);case ViewInput_Touch():
return touch(_that);case ViewInput_Pen():
return pen(_that);case ViewInput_Pad():
return pad(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ViewInput_Move value)?  move,TResult? Function( ViewInput_MoveTo value)?  moveTo,TResult? Function( ViewInput_Button value)?  button,TResult? Function( ViewInput_Scroll value)?  scroll,TResult? Function( ViewInput_Key value)?  key,TResult? Function( ViewInput_Text value)?  text,TResult? Function( ViewInput_ReleaseAll value)?  releaseAll,TResult? Function( ViewInput_Touch value)?  touch,TResult? Function( ViewInput_Pen value)?  pen,TResult? Function( ViewInput_Pad value)?  pad,}){
final _that = this;
switch (_that) {
case ViewInput_Move() when move != null:
return move(_that);case ViewInput_MoveTo() when moveTo != null:
return moveTo(_that);case ViewInput_Button() when button != null:
return button(_that);case ViewInput_Scroll() when scroll != null:
return scroll(_that);case ViewInput_Key() when key != null:
return key(_that);case ViewInput_Text() when text != null:
return text(_that);case ViewInput_ReleaseAll() when releaseAll != null:
return releaseAll(_that);case ViewInput_Touch() when touch != null:
return touch(_that);case ViewInput_Pen() when pen != null:
return pen(_that);case ViewInput_Pad() when pad != null:
return pad(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( double dx,  double dy)?  move,TResult Function( String display,  int x,  int y)?  moveTo,TResult Function( MouseButton button,  bool down)?  button,TResult Function( double dx,  double dy)?  scroll,TResult Function( int usage,  bool down)?  key,TResult Function( String text)?  text,TResult Function()?  releaseAll,TResult Function( String display,  List<ViewFinger> fingers)?  touch,TResult Function( String display,  ViewPen? pen)?  pen,TResult Function( int id,  ViewPad? pad)?  pad,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ViewInput_Move() when move != null:
return move(_that.dx,_that.dy);case ViewInput_MoveTo() when moveTo != null:
return moveTo(_that.display,_that.x,_that.y);case ViewInput_Button() when button != null:
return button(_that.button,_that.down);case ViewInput_Scroll() when scroll != null:
return scroll(_that.dx,_that.dy);case ViewInput_Key() when key != null:
return key(_that.usage,_that.down);case ViewInput_Text() when text != null:
return text(_that.text);case ViewInput_ReleaseAll() when releaseAll != null:
return releaseAll();case ViewInput_Touch() when touch != null:
return touch(_that.display,_that.fingers);case ViewInput_Pen() when pen != null:
return pen(_that.display,_that.pen);case ViewInput_Pad() when pad != null:
return pad(_that.id,_that.pad);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( double dx,  double dy)  move,required TResult Function( String display,  int x,  int y)  moveTo,required TResult Function( MouseButton button,  bool down)  button,required TResult Function( double dx,  double dy)  scroll,required TResult Function( int usage,  bool down)  key,required TResult Function( String text)  text,required TResult Function()  releaseAll,required TResult Function( String display,  List<ViewFinger> fingers)  touch,required TResult Function( String display,  ViewPen? pen)  pen,required TResult Function( int id,  ViewPad? pad)  pad,}) {final _that = this;
switch (_that) {
case ViewInput_Move():
return move(_that.dx,_that.dy);case ViewInput_MoveTo():
return moveTo(_that.display,_that.x,_that.y);case ViewInput_Button():
return button(_that.button,_that.down);case ViewInput_Scroll():
return scroll(_that.dx,_that.dy);case ViewInput_Key():
return key(_that.usage,_that.down);case ViewInput_Text():
return text(_that.text);case ViewInput_ReleaseAll():
return releaseAll();case ViewInput_Touch():
return touch(_that.display,_that.fingers);case ViewInput_Pen():
return pen(_that.display,_that.pen);case ViewInput_Pad():
return pad(_that.id,_that.pad);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( double dx,  double dy)?  move,TResult? Function( String display,  int x,  int y)?  moveTo,TResult? Function( MouseButton button,  bool down)?  button,TResult? Function( double dx,  double dy)?  scroll,TResult? Function( int usage,  bool down)?  key,TResult? Function( String text)?  text,TResult? Function()?  releaseAll,TResult? Function( String display,  List<ViewFinger> fingers)?  touch,TResult? Function( String display,  ViewPen? pen)?  pen,TResult? Function( int id,  ViewPad? pad)?  pad,}) {final _that = this;
switch (_that) {
case ViewInput_Move() when move != null:
return move(_that.dx,_that.dy);case ViewInput_MoveTo() when moveTo != null:
return moveTo(_that.display,_that.x,_that.y);case ViewInput_Button() when button != null:
return button(_that.button,_that.down);case ViewInput_Scroll() when scroll != null:
return scroll(_that.dx,_that.dy);case ViewInput_Key() when key != null:
return key(_that.usage,_that.down);case ViewInput_Text() when text != null:
return text(_that.text);case ViewInput_ReleaseAll() when releaseAll != null:
return releaseAll();case ViewInput_Touch() when touch != null:
return touch(_that.display,_that.fingers);case ViewInput_Pen() when pen != null:
return pen(_that.display,_that.pen);case ViewInput_Pad() when pad != null:
return pad(_that.id,_that.pad);case _:
  return null;

}
}

}

/// @nodoc


class ViewInput_Move extends ViewInput {
  const ViewInput_Move({required this.dx, required this.dy}): super._();
  

 final  double dx;
 final  double dy;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_MoveCopyWith<ViewInput_Move> get copyWith => _$ViewInput_MoveCopyWithImpl<ViewInput_Move>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Move&&(identical(other.dx, dx) || other.dx == dx)&&(identical(other.dy, dy) || other.dy == dy));
}


@override
int get hashCode {
    return Object.hash(runtimeType,dx,dy);
}

@override
String toString() {
    return 'ViewInput.move(dx: $dx, dy: $dy)';
}


}

/// @nodoc
abstract mixin class $ViewInput_MoveCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_MoveCopyWith(ViewInput_Move value, $Res Function(ViewInput_Move) _then) = _$ViewInput_MoveCopyWithImpl;
@useResult
$Res call({
 double dx, double dy
});




}
/// @nodoc
class _$ViewInput_MoveCopyWithImpl<$Res>
    implements $ViewInput_MoveCopyWith<$Res> {
  _$ViewInput_MoveCopyWithImpl(this._self, this._then);

  final ViewInput_Move _self;
  final $Res Function(ViewInput_Move) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? dx = null,Object? dy = null,}) {
  return _then(ViewInput_Move(
dx: null == dx ? _self.dx : dx // ignore: cast_nullable_to_non_nullable
as double,dy: null == dy ? _self.dy : dy // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class ViewInput_MoveTo extends ViewInput {
  const ViewInput_MoveTo({required this.display, required this.x, required this.y}): super._();
  

 final  String display;
 final  int x;
 final  int y;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_MoveToCopyWith<ViewInput_MoveTo> get copyWith => _$ViewInput_MoveToCopyWithImpl<ViewInput_MoveTo>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_MoveTo&&(identical(other.display, display) || other.display == display)&&(identical(other.x, x) || other.x == x)&&(identical(other.y, y) || other.y == y));
}


@override
int get hashCode {
    return Object.hash(runtimeType,display,x,y);
}

@override
String toString() {
    return 'ViewInput.moveTo(display: $display, x: $x, y: $y)';
}


}

/// @nodoc
abstract mixin class $ViewInput_MoveToCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_MoveToCopyWith(ViewInput_MoveTo value, $Res Function(ViewInput_MoveTo) _then) = _$ViewInput_MoveToCopyWithImpl;
@useResult
$Res call({
 String display, int x, int y
});




}
/// @nodoc
class _$ViewInput_MoveToCopyWithImpl<$Res>
    implements $ViewInput_MoveToCopyWith<$Res> {
  _$ViewInput_MoveToCopyWithImpl(this._self, this._then);

  final ViewInput_MoveTo _self;
  final $Res Function(ViewInput_MoveTo) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? display = null,Object? x = null,Object? y = null,}) {
  return _then(ViewInput_MoveTo(
display: null == display ? _self.display : display // ignore: cast_nullable_to_non_nullable
as String,x: null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as int,y: null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class ViewInput_Button extends ViewInput {
  const ViewInput_Button({required this.button, required this.down}): super._();
  

 final  MouseButton button;
 final  bool down;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_ButtonCopyWith<ViewInput_Button> get copyWith => _$ViewInput_ButtonCopyWithImpl<ViewInput_Button>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Button&&(identical(other.button, button) || other.button == button)&&(identical(other.down, down) || other.down == down));
}


@override
int get hashCode {
    return Object.hash(runtimeType,button,down);
}

@override
String toString() {
    return 'ViewInput.button(button: $button, down: $down)';
}


}

/// @nodoc
abstract mixin class $ViewInput_ButtonCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_ButtonCopyWith(ViewInput_Button value, $Res Function(ViewInput_Button) _then) = _$ViewInput_ButtonCopyWithImpl;
@useResult
$Res call({
 MouseButton button, bool down
});




}
/// @nodoc
class _$ViewInput_ButtonCopyWithImpl<$Res>
    implements $ViewInput_ButtonCopyWith<$Res> {
  _$ViewInput_ButtonCopyWithImpl(this._self, this._then);

  final ViewInput_Button _self;
  final $Res Function(ViewInput_Button) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? button = null,Object? down = null,}) {
  return _then(ViewInput_Button(
button: null == button ? _self.button : button // ignore: cast_nullable_to_non_nullable
as MouseButton,down: null == down ? _self.down : down // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class ViewInput_Scroll extends ViewInput {
  const ViewInput_Scroll({required this.dx, required this.dy}): super._();
  

 final  double dx;
 final  double dy;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_ScrollCopyWith<ViewInput_Scroll> get copyWith => _$ViewInput_ScrollCopyWithImpl<ViewInput_Scroll>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Scroll&&(identical(other.dx, dx) || other.dx == dx)&&(identical(other.dy, dy) || other.dy == dy));
}


@override
int get hashCode {
    return Object.hash(runtimeType,dx,dy);
}

@override
String toString() {
    return 'ViewInput.scroll(dx: $dx, dy: $dy)';
}


}

/// @nodoc
abstract mixin class $ViewInput_ScrollCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_ScrollCopyWith(ViewInput_Scroll value, $Res Function(ViewInput_Scroll) _then) = _$ViewInput_ScrollCopyWithImpl;
@useResult
$Res call({
 double dx, double dy
});




}
/// @nodoc
class _$ViewInput_ScrollCopyWithImpl<$Res>
    implements $ViewInput_ScrollCopyWith<$Res> {
  _$ViewInput_ScrollCopyWithImpl(this._self, this._then);

  final ViewInput_Scroll _self;
  final $Res Function(ViewInput_Scroll) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? dx = null,Object? dy = null,}) {
  return _then(ViewInput_Scroll(
dx: null == dx ? _self.dx : dx // ignore: cast_nullable_to_non_nullable
as double,dy: null == dy ? _self.dy : dy // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class ViewInput_Key extends ViewInput {
  const ViewInput_Key({required this.usage, required this.down}): super._();
  

 final  int usage;
 final  bool down;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_KeyCopyWith<ViewInput_Key> get copyWith => _$ViewInput_KeyCopyWithImpl<ViewInput_Key>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Key&&(identical(other.usage, usage) || other.usage == usage)&&(identical(other.down, down) || other.down == down));
}


@override
int get hashCode {
    return Object.hash(runtimeType,usage,down);
}

@override
String toString() {
    return 'ViewInput.key(usage: $usage, down: $down)';
}


}

/// @nodoc
abstract mixin class $ViewInput_KeyCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_KeyCopyWith(ViewInput_Key value, $Res Function(ViewInput_Key) _then) = _$ViewInput_KeyCopyWithImpl;
@useResult
$Res call({
 int usage, bool down
});




}
/// @nodoc
class _$ViewInput_KeyCopyWithImpl<$Res>
    implements $ViewInput_KeyCopyWith<$Res> {
  _$ViewInput_KeyCopyWithImpl(this._self, this._then);

  final ViewInput_Key _self;
  final $Res Function(ViewInput_Key) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? usage = null,Object? down = null,}) {
  return _then(ViewInput_Key(
usage: null == usage ? _self.usage : usage // ignore: cast_nullable_to_non_nullable
as int,down: null == down ? _self.down : down // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class ViewInput_Text extends ViewInput {
  const ViewInput_Text({required this.text}): super._();
  

 final  String text;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_TextCopyWith<ViewInput_Text> get copyWith => _$ViewInput_TextCopyWithImpl<ViewInput_Text>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Text&&(identical(other.text, text) || other.text == text));
}


@override
int get hashCode {
    return Object.hash(runtimeType,text);
}

@override
String toString() {
    return 'ViewInput.text(text: $text)';
}


}

/// @nodoc
abstract mixin class $ViewInput_TextCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_TextCopyWith(ViewInput_Text value, $Res Function(ViewInput_Text) _then) = _$ViewInput_TextCopyWithImpl;
@useResult
$Res call({
 String text
});




}
/// @nodoc
class _$ViewInput_TextCopyWithImpl<$Res>
    implements $ViewInput_TextCopyWith<$Res> {
  _$ViewInput_TextCopyWithImpl(this._self, this._then);

  final ViewInput_Text _self;
  final $Res Function(ViewInput_Text) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? text = null,}) {
  return _then(ViewInput_Text(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class ViewInput_ReleaseAll extends ViewInput {
  const ViewInput_ReleaseAll(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_ReleaseAll);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'ViewInput.releaseAll()';
}


}




/// @nodoc


class ViewInput_Touch extends ViewInput {
  const ViewInput_Touch({required this.display, required  List<ViewFinger> fingers}): _fingers = fingers,super._();
  

 final  String display;
 final  List<ViewFinger> _fingers;
 List<ViewFinger> get fingers {
  if (_fingers is EqualUnmodifiableListView) return _fingers;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_fingers);
}


/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_TouchCopyWith<ViewInput_Touch> get copyWith => _$ViewInput_TouchCopyWithImpl<ViewInput_Touch>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Touch&&(identical(other.display, display) || other.display == display)&&const DeepCollectionEquality().equals(other.fingers, _fingers));
}


@override
int get hashCode {
    return Object.hash(runtimeType,display,const DeepCollectionEquality().hash(_fingers));
}

@override
String toString() {
    return 'ViewInput.touch(display: $display, fingers: $fingers)';
}


}

/// @nodoc
abstract mixin class $ViewInput_TouchCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_TouchCopyWith(ViewInput_Touch value, $Res Function(ViewInput_Touch) _then) = _$ViewInput_TouchCopyWithImpl;
@useResult
$Res call({
 String display, List<ViewFinger> fingers
});




}
/// @nodoc
class _$ViewInput_TouchCopyWithImpl<$Res>
    implements $ViewInput_TouchCopyWith<$Res> {
  _$ViewInput_TouchCopyWithImpl(this._self, this._then);

  final ViewInput_Touch _self;
  final $Res Function(ViewInput_Touch) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? display = null,Object? fingers = null,}) {
  return _then(ViewInput_Touch(
display: null == display ? _self.display : display // ignore: cast_nullable_to_non_nullable
as String,fingers: null == fingers ? _self._fingers : fingers // ignore: cast_nullable_to_non_nullable
as List<ViewFinger>,
  ));
}


}

/// @nodoc


class ViewInput_Pen extends ViewInput {
  const ViewInput_Pen({required this.display, this.pen}): super._();
  

 final  String display;
 final  ViewPen? pen;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_PenCopyWith<ViewInput_Pen> get copyWith => _$ViewInput_PenCopyWithImpl<ViewInput_Pen>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Pen&&(identical(other.display, display) || other.display == display)&&(identical(other.pen, pen) || other.pen == pen));
}


@override
int get hashCode {
    return Object.hash(runtimeType,display,pen);
}

@override
String toString() {
    return 'ViewInput.pen(display: $display, pen: $pen)';
}


}

/// @nodoc
abstract mixin class $ViewInput_PenCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_PenCopyWith(ViewInput_Pen value, $Res Function(ViewInput_Pen) _then) = _$ViewInput_PenCopyWithImpl;
@useResult
$Res call({
 String display, ViewPen? pen
});




}
/// @nodoc
class _$ViewInput_PenCopyWithImpl<$Res>
    implements $ViewInput_PenCopyWith<$Res> {
  _$ViewInput_PenCopyWithImpl(this._self, this._then);

  final ViewInput_Pen _self;
  final $Res Function(ViewInput_Pen) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? display = null,Object? pen = freezed,}) {
  return _then(ViewInput_Pen(
display: null == display ? _self.display : display // ignore: cast_nullable_to_non_nullable
as String,pen: freezed == pen ? _self.pen : pen // ignore: cast_nullable_to_non_nullable
as ViewPen?,
  ));
}


}

/// @nodoc


class ViewInput_Pad extends ViewInput {
  const ViewInput_Pad({required this.id, this.pad}): super._();
  

 final  int id;
 final  ViewPad? pad;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ViewInput_PadCopyWith<ViewInput_Pad> get copyWith => _$ViewInput_PadCopyWithImpl<ViewInput_Pad>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is ViewInput_Pad&&(identical(other.id, id) || other.id == id)&&(identical(other.pad, pad) || other.pad == pad));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id,pad);
}

@override
String toString() {
    return 'ViewInput.pad(id: $id, pad: $pad)';
}


}

/// @nodoc
abstract mixin class $ViewInput_PadCopyWith<$Res> implements $ViewInputCopyWith<$Res> {
  factory $ViewInput_PadCopyWith(ViewInput_Pad value, $Res Function(ViewInput_Pad) _then) = _$ViewInput_PadCopyWithImpl;
@useResult
$Res call({
 int id, ViewPad? pad
});




}
/// @nodoc
class _$ViewInput_PadCopyWithImpl<$Res>
    implements $ViewInput_PadCopyWith<$Res> {
  _$ViewInput_PadCopyWithImpl(this._self, this._then);

  final ViewInput_Pad _self;
  final $Res Function(ViewInput_Pad) _then;

/// Create a copy of ViewInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? id = null,Object? pad = freezed,}) {
  return _then(ViewInput_Pad(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,pad: freezed == pad ? _self.pad : pad // ignore: cast_nullable_to_non_nullable
as ViewPad?,
  ));
}


}

// dart format on
