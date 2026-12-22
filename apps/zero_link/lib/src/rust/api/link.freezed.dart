// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'link.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$LinkEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'LinkEvent()';
}


}

/// @nodoc
class $LinkEventCopyWith<$Res>  {
$LinkEventCopyWith(LinkEvent _, $Res Function(LinkEvent) __);
}


/// Adds pattern-matching-related methods to [LinkEvent].
extension LinkEventPatterns on LinkEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( LinkEvent_Connected value)?  connected,TResult Function( LinkEvent_Disconnected value)?  disconnected,TResult Function( LinkEvent_Rtt value)?  rtt,required TResult orElse(),}){
final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that);case LinkEvent_Rtt() when rtt != null:
return rtt(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( LinkEvent_Connected value)  connected,required TResult Function( LinkEvent_Disconnected value)  disconnected,required TResult Function( LinkEvent_Rtt value)  rtt,}){
final _that = this;
switch (_that) {
case LinkEvent_Connected():
return connected(_that);case LinkEvent_Disconnected():
return disconnected(_that);case LinkEvent_Rtt():
return rtt(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( LinkEvent_Connected value)?  connected,TResult? Function( LinkEvent_Disconnected value)?  disconnected,TResult? Function( LinkEvent_Rtt value)?  rtt,}){
final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that);case LinkEvent_Rtt() when rtt != null:
return rtt(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( PeerInfo peer)?  connected,TResult Function( String fingerprint)?  disconnected,TResult Function( String fingerprint,  int micros)?  rtt,required TResult orElse(),}) {final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that.peer);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that.fingerprint);case LinkEvent_Rtt() when rtt != null:
return rtt(_that.fingerprint,_that.micros);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( PeerInfo peer)  connected,required TResult Function( String fingerprint)  disconnected,required TResult Function( String fingerprint,  int micros)  rtt,}) {final _that = this;
switch (_that) {
case LinkEvent_Connected():
return connected(_that.peer);case LinkEvent_Disconnected():
return disconnected(_that.fingerprint);case LinkEvent_Rtt():
return rtt(_that.fingerprint,_that.micros);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( PeerInfo peer)?  connected,TResult? Function( String fingerprint)?  disconnected,TResult? Function( String fingerprint,  int micros)?  rtt,}) {final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that.peer);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that.fingerprint);case LinkEvent_Rtt() when rtt != null:
return rtt(_that.fingerprint,_that.micros);case _:
  return null;

}
}

}

/// @nodoc


class LinkEvent_Connected extends LinkEvent {
  const LinkEvent_Connected({required this.peer}): super._();
  

 final  PeerInfo peer;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_ConnectedCopyWith<LinkEvent_Connected> get copyWith => _$LinkEvent_ConnectedCopyWithImpl<LinkEvent_Connected>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_Connected&&(identical(other.peer, peer) || other.peer == peer));
}


@override
int get hashCode {
    return Object.hash(runtimeType,peer);
}

@override
String toString() {
    return 'LinkEvent.connected(peer: $peer)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_ConnectedCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_ConnectedCopyWith(LinkEvent_Connected value, $Res Function(LinkEvent_Connected) _then) = _$LinkEvent_ConnectedCopyWithImpl;
@useResult
$Res call({
 PeerInfo peer
});




}
/// @nodoc
class _$LinkEvent_ConnectedCopyWithImpl<$Res>
    implements $LinkEvent_ConnectedCopyWith<$Res> {
  _$LinkEvent_ConnectedCopyWithImpl(this._self, this._then);

  final LinkEvent_Connected _self;
  final $Res Function(LinkEvent_Connected) _then;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? peer = null,}) {
  return _then(LinkEvent_Connected(
peer: null == peer ? _self.peer : peer // ignore: cast_nullable_to_non_nullable
as PeerInfo,
  ));
}


}

/// @nodoc


class LinkEvent_Disconnected extends LinkEvent {
  const LinkEvent_Disconnected({required this.fingerprint}): super._();
  

 final  String fingerprint;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_DisconnectedCopyWith<LinkEvent_Disconnected> get copyWith => _$LinkEvent_DisconnectedCopyWithImpl<LinkEvent_Disconnected>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_Disconnected&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint);
}

@override
String toString() {
    return 'LinkEvent.disconnected(fingerprint: $fingerprint)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_DisconnectedCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_DisconnectedCopyWith(LinkEvent_Disconnected value, $Res Function(LinkEvent_Disconnected) _then) = _$LinkEvent_DisconnectedCopyWithImpl;
@useResult
$Res call({
 String fingerprint
});




}
/// @nodoc
class _$LinkEvent_DisconnectedCopyWithImpl<$Res>
    implements $LinkEvent_DisconnectedCopyWith<$Res> {
  _$LinkEvent_DisconnectedCopyWithImpl(this._self, this._then);

  final LinkEvent_Disconnected _self;
  final $Res Function(LinkEvent_Disconnected) _then;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,}) {
  return _then(LinkEvent_Disconnected(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class LinkEvent_Rtt extends LinkEvent {
  const LinkEvent_Rtt({required this.fingerprint, required this.micros}): super._();
  

 final  String fingerprint;
 final  int micros;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_RttCopyWith<LinkEvent_Rtt> get copyWith => _$LinkEvent_RttCopyWithImpl<LinkEvent_Rtt>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_Rtt&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint)&&(identical(other.micros, micros) || other.micros == micros));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint,micros);
}

@override
String toString() {
    return 'LinkEvent.rtt(fingerprint: $fingerprint, micros: $micros)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_RttCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_RttCopyWith(LinkEvent_Rtt value, $Res Function(LinkEvent_Rtt) _then) = _$LinkEvent_RttCopyWithImpl;
@useResult
$Res call({
 String fingerprint, int micros
});




}
/// @nodoc
class _$LinkEvent_RttCopyWithImpl<$Res>
    implements $LinkEvent_RttCopyWith<$Res> {
  _$LinkEvent_RttCopyWithImpl(this._self, this._then);

  final LinkEvent_Rtt _self;
  final $Res Function(LinkEvent_Rtt) _then;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,Object? micros = null,}) {
  return _then(LinkEvent_Rtt(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,micros: null == micros ? _self.micros : micros // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
