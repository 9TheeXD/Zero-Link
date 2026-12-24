// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'system.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$PlayerKey {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PlayerKey);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'PlayerKey()';
}


}

/// @nodoc
class $PlayerKeyCopyWith<$Res>  {
$PlayerKeyCopyWith(PlayerKey _, $Res Function(PlayerKey) __);
}


/// Adds pattern-matching-related methods to [PlayerKey].
extension PlayerKeyPatterns on PlayerKey {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( PlayerKey_PlayPause value)?  playPause,TResult Function( PlayerKey_Next value)?  next,TResult Function( PlayerKey_Previous value)?  previous,TResult Function( PlayerKey_Seek value)?  seek,required TResult orElse(),}){
final _that = this;
switch (_that) {
case PlayerKey_PlayPause() when playPause != null:
return playPause(_that);case PlayerKey_Next() when next != null:
return next(_that);case PlayerKey_Previous() when previous != null:
return previous(_that);case PlayerKey_Seek() when seek != null:
return seek(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( PlayerKey_PlayPause value)  playPause,required TResult Function( PlayerKey_Next value)  next,required TResult Function( PlayerKey_Previous value)  previous,required TResult Function( PlayerKey_Seek value)  seek,}){
final _that = this;
switch (_that) {
case PlayerKey_PlayPause():
return playPause(_that);case PlayerKey_Next():
return next(_that);case PlayerKey_Previous():
return previous(_that);case PlayerKey_Seek():
return seek(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( PlayerKey_PlayPause value)?  playPause,TResult? Function( PlayerKey_Next value)?  next,TResult? Function( PlayerKey_Previous value)?  previous,TResult? Function( PlayerKey_Seek value)?  seek,}){
final _that = this;
switch (_that) {
case PlayerKey_PlayPause() when playPause != null:
return playPause(_that);case PlayerKey_Next() when next != null:
return next(_that);case PlayerKey_Previous() when previous != null:
return previous(_that);case PlayerKey_Seek() when seek != null:
return seek(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  playPause,TResult Function()?  next,TResult Function()?  previous,TResult Function( int to)?  seek,required TResult orElse(),}) {final _that = this;
switch (_that) {
case PlayerKey_PlayPause() when playPause != null:
return playPause();case PlayerKey_Next() when next != null:
return next();case PlayerKey_Previous() when previous != null:
return previous();case PlayerKey_Seek() when seek != null:
return seek(_that.to);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  playPause,required TResult Function()  next,required TResult Function()  previous,required TResult Function( int to)  seek,}) {final _that = this;
switch (_that) {
case PlayerKey_PlayPause():
return playPause();case PlayerKey_Next():
return next();case PlayerKey_Previous():
return previous();case PlayerKey_Seek():
return seek(_that.to);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  playPause,TResult? Function()?  next,TResult? Function()?  previous,TResult? Function( int to)?  seek,}) {final _that = this;
switch (_that) {
case PlayerKey_PlayPause() when playPause != null:
return playPause();case PlayerKey_Next() when next != null:
return next();case PlayerKey_Previous() when previous != null:
return previous();case PlayerKey_Seek() when seek != null:
return seek(_that.to);case _:
  return null;

}
}

}

/// @nodoc


class PlayerKey_PlayPause extends PlayerKey {
  const PlayerKey_PlayPause(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PlayerKey_PlayPause);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'PlayerKey.playPause()';
}


}




/// @nodoc


class PlayerKey_Next extends PlayerKey {
  const PlayerKey_Next(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PlayerKey_Next);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'PlayerKey.next()';
}


}




/// @nodoc


class PlayerKey_Previous extends PlayerKey {
  const PlayerKey_Previous(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PlayerKey_Previous);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'PlayerKey.previous()';
}


}




/// @nodoc


class PlayerKey_Seek extends PlayerKey {
  const PlayerKey_Seek({required this.to}): super._();
  

 final  int to;

/// Create a copy of PlayerKey
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PlayerKey_SeekCopyWith<PlayerKey_Seek> get copyWith => _$PlayerKey_SeekCopyWithImpl<PlayerKey_Seek>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is PlayerKey_Seek&&(identical(other.to, to) || other.to == to));
}


@override
int get hashCode {
    return Object.hash(runtimeType,to);
}

@override
String toString() {
    return 'PlayerKey.seek(to: $to)';
}


}

/// @nodoc
abstract mixin class $PlayerKey_SeekCopyWith<$Res> implements $PlayerKeyCopyWith<$Res> {
  factory $PlayerKey_SeekCopyWith(PlayerKey_Seek value, $Res Function(PlayerKey_Seek) _then) = _$PlayerKey_SeekCopyWithImpl;
@useResult
$Res call({
 int to
});




}
/// @nodoc
class _$PlayerKey_SeekCopyWithImpl<$Res>
    implements $PlayerKey_SeekCopyWith<$Res> {
  _$PlayerKey_SeekCopyWithImpl(this._self, this._then);

  final PlayerKey_Seek _self;
  final $Res Function(PlayerKey_Seek) _then;

/// Create a copy of PlayerKey
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? to = null,}) {
  return _then(PlayerKey_Seek(
to: null == to ? _self.to : to // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
mixin _$VolumeChange {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VolumeChange);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VolumeChange()';
}


}

/// @nodoc
class $VolumeChangeCopyWith<$Res>  {
$VolumeChangeCopyWith(VolumeChange _, $Res Function(VolumeChange) __);
}


/// Adds pattern-matching-related methods to [VolumeChange].
extension VolumeChangePatterns on VolumeChange {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( VolumeChange_To value)?  to,TResult Function( VolumeChange_By value)?  by,TResult Function( VolumeChange_Mute value)?  mute,TResult Function( VolumeChange_ToggleMute value)?  toggleMute,required TResult orElse(),}){
final _that = this;
switch (_that) {
case VolumeChange_To() when to != null:
return to(_that);case VolumeChange_By() when by != null:
return by(_that);case VolumeChange_Mute() when mute != null:
return mute(_that);case VolumeChange_ToggleMute() when toggleMute != null:
return toggleMute(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( VolumeChange_To value)  to,required TResult Function( VolumeChange_By value)  by,required TResult Function( VolumeChange_Mute value)  mute,required TResult Function( VolumeChange_ToggleMute value)  toggleMute,}){
final _that = this;
switch (_that) {
case VolumeChange_To():
return to(_that);case VolumeChange_By():
return by(_that);case VolumeChange_Mute():
return mute(_that);case VolumeChange_ToggleMute():
return toggleMute(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( VolumeChange_To value)?  to,TResult? Function( VolumeChange_By value)?  by,TResult? Function( VolumeChange_Mute value)?  mute,TResult? Function( VolumeChange_ToggleMute value)?  toggleMute,}){
final _that = this;
switch (_that) {
case VolumeChange_To() when to != null:
return to(_that);case VolumeChange_By() when by != null:
return by(_that);case VolumeChange_Mute() when mute != null:
return mute(_that);case VolumeChange_ToggleMute() when toggleMute != null:
return toggleMute(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( int percent)?  to,TResult Function( int percent)?  by,TResult Function( bool muted)?  mute,TResult Function()?  toggleMute,required TResult orElse(),}) {final _that = this;
switch (_that) {
case VolumeChange_To() when to != null:
return to(_that.percent);case VolumeChange_By() when by != null:
return by(_that.percent);case VolumeChange_Mute() when mute != null:
return mute(_that.muted);case VolumeChange_ToggleMute() when toggleMute != null:
return toggleMute();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( int percent)  to,required TResult Function( int percent)  by,required TResult Function( bool muted)  mute,required TResult Function()  toggleMute,}) {final _that = this;
switch (_that) {
case VolumeChange_To():
return to(_that.percent);case VolumeChange_By():
return by(_that.percent);case VolumeChange_Mute():
return mute(_that.muted);case VolumeChange_ToggleMute():
return toggleMute();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( int percent)?  to,TResult? Function( int percent)?  by,TResult? Function( bool muted)?  mute,TResult? Function()?  toggleMute,}) {final _that = this;
switch (_that) {
case VolumeChange_To() when to != null:
return to(_that.percent);case VolumeChange_By() when by != null:
return by(_that.percent);case VolumeChange_Mute() when mute != null:
return mute(_that.muted);case VolumeChange_ToggleMute() when toggleMute != null:
return toggleMute();case _:
  return null;

}
}

}

/// @nodoc


class VolumeChange_To extends VolumeChange {
  const VolumeChange_To({required this.percent}): super._();
  

 final  int percent;

/// Create a copy of VolumeChange
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VolumeChange_ToCopyWith<VolumeChange_To> get copyWith => _$VolumeChange_ToCopyWithImpl<VolumeChange_To>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VolumeChange_To&&(identical(other.percent, percent) || other.percent == percent));
}


@override
int get hashCode {
    return Object.hash(runtimeType,percent);
}

@override
String toString() {
    return 'VolumeChange.to(percent: $percent)';
}


}

/// @nodoc
abstract mixin class $VolumeChange_ToCopyWith<$Res> implements $VolumeChangeCopyWith<$Res> {
  factory $VolumeChange_ToCopyWith(VolumeChange_To value, $Res Function(VolumeChange_To) _then) = _$VolumeChange_ToCopyWithImpl;
@useResult
$Res call({
 int percent
});




}
/// @nodoc
class _$VolumeChange_ToCopyWithImpl<$Res>
    implements $VolumeChange_ToCopyWith<$Res> {
  _$VolumeChange_ToCopyWithImpl(this._self, this._then);

  final VolumeChange_To _self;
  final $Res Function(VolumeChange_To) _then;

/// Create a copy of VolumeChange
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? percent = null,}) {
  return _then(VolumeChange_To(
percent: null == percent ? _self.percent : percent // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class VolumeChange_By extends VolumeChange {
  const VolumeChange_By({required this.percent}): super._();
  

 final  int percent;

/// Create a copy of VolumeChange
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VolumeChange_ByCopyWith<VolumeChange_By> get copyWith => _$VolumeChange_ByCopyWithImpl<VolumeChange_By>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VolumeChange_By&&(identical(other.percent, percent) || other.percent == percent));
}


@override
int get hashCode {
    return Object.hash(runtimeType,percent);
}

@override
String toString() {
    return 'VolumeChange.by(percent: $percent)';
}


}

/// @nodoc
abstract mixin class $VolumeChange_ByCopyWith<$Res> implements $VolumeChangeCopyWith<$Res> {
  factory $VolumeChange_ByCopyWith(VolumeChange_By value, $Res Function(VolumeChange_By) _then) = _$VolumeChange_ByCopyWithImpl;
@useResult
$Res call({
 int percent
});




}
/// @nodoc
class _$VolumeChange_ByCopyWithImpl<$Res>
    implements $VolumeChange_ByCopyWith<$Res> {
  _$VolumeChange_ByCopyWithImpl(this._self, this._then);

  final VolumeChange_By _self;
  final $Res Function(VolumeChange_By) _then;

/// Create a copy of VolumeChange
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? percent = null,}) {
  return _then(VolumeChange_By(
percent: null == percent ? _self.percent : percent // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class VolumeChange_Mute extends VolumeChange {
  const VolumeChange_Mute({required this.muted}): super._();
  

 final  bool muted;

/// Create a copy of VolumeChange
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VolumeChange_MuteCopyWith<VolumeChange_Mute> get copyWith => _$VolumeChange_MuteCopyWithImpl<VolumeChange_Mute>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VolumeChange_Mute&&(identical(other.muted, muted) || other.muted == muted));
}


@override
int get hashCode {
    return Object.hash(runtimeType,muted);
}

@override
String toString() {
    return 'VolumeChange.mute(muted: $muted)';
}


}

/// @nodoc
abstract mixin class $VolumeChange_MuteCopyWith<$Res> implements $VolumeChangeCopyWith<$Res> {
  factory $VolumeChange_MuteCopyWith(VolumeChange_Mute value, $Res Function(VolumeChange_Mute) _then) = _$VolumeChange_MuteCopyWithImpl;
@useResult
$Res call({
 bool muted
});




}
/// @nodoc
class _$VolumeChange_MuteCopyWithImpl<$Res>
    implements $VolumeChange_MuteCopyWith<$Res> {
  _$VolumeChange_MuteCopyWithImpl(this._self, this._then);

  final VolumeChange_Mute _self;
  final $Res Function(VolumeChange_Mute) _then;

/// Create a copy of VolumeChange
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? muted = null,}) {
  return _then(VolumeChange_Mute(
muted: null == muted ? _self.muted : muted // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class VolumeChange_ToggleMute extends VolumeChange {
  const VolumeChange_ToggleMute(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is VolumeChange_ToggleMute);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'VolumeChange.toggleMute()';
}


}




// dart format on
