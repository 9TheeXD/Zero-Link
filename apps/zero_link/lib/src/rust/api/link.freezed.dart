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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( LinkEvent_Connected value)?  connected,TResult Function( LinkEvent_Changed value)?  changed,TResult Function( LinkEvent_Disconnected value)?  disconnected,TResult Function( LinkEvent_Rtt value)?  rtt,TResult Function( LinkEvent_Nearby value)?  nearby,TResult Function( LinkEvent_NearbyGone value)?  nearbyGone,TResult Function( LinkEvent_CodeUsed value)?  codeUsed,TResult Function( LinkEvent_CodeLocked value)?  codeLocked,TResult Function( LinkEvent_Outside value)?  outside,required TResult orElse(),}){
final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that);case LinkEvent_Changed() when changed != null:
return changed(_that);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that);case LinkEvent_Rtt() when rtt != null:
return rtt(_that);case LinkEvent_Nearby() when nearby != null:
return nearby(_that);case LinkEvent_NearbyGone() when nearbyGone != null:
return nearbyGone(_that);case LinkEvent_CodeUsed() when codeUsed != null:
return codeUsed(_that);case LinkEvent_CodeLocked() when codeLocked != null:
return codeLocked(_that);case LinkEvent_Outside() when outside != null:
return outside(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( LinkEvent_Connected value)  connected,required TResult Function( LinkEvent_Changed value)  changed,required TResult Function( LinkEvent_Disconnected value)  disconnected,required TResult Function( LinkEvent_Rtt value)  rtt,required TResult Function( LinkEvent_Nearby value)  nearby,required TResult Function( LinkEvent_NearbyGone value)  nearbyGone,required TResult Function( LinkEvent_CodeUsed value)  codeUsed,required TResult Function( LinkEvent_CodeLocked value)  codeLocked,required TResult Function( LinkEvent_Outside value)  outside,}){
final _that = this;
switch (_that) {
case LinkEvent_Connected():
return connected(_that);case LinkEvent_Changed():
return changed(_that);case LinkEvent_Disconnected():
return disconnected(_that);case LinkEvent_Rtt():
return rtt(_that);case LinkEvent_Nearby():
return nearby(_that);case LinkEvent_NearbyGone():
return nearbyGone(_that);case LinkEvent_CodeUsed():
return codeUsed(_that);case LinkEvent_CodeLocked():
return codeLocked(_that);case LinkEvent_Outside():
return outside(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( LinkEvent_Connected value)?  connected,TResult? Function( LinkEvent_Changed value)?  changed,TResult? Function( LinkEvent_Disconnected value)?  disconnected,TResult? Function( LinkEvent_Rtt value)?  rtt,TResult? Function( LinkEvent_Nearby value)?  nearby,TResult? Function( LinkEvent_NearbyGone value)?  nearbyGone,TResult? Function( LinkEvent_CodeUsed value)?  codeUsed,TResult? Function( LinkEvent_CodeLocked value)?  codeLocked,TResult? Function( LinkEvent_Outside value)?  outside,}){
final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that);case LinkEvent_Changed() when changed != null:
return changed(_that);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that);case LinkEvent_Rtt() when rtt != null:
return rtt(_that);case LinkEvent_Nearby() when nearby != null:
return nearby(_that);case LinkEvent_NearbyGone() when nearbyGone != null:
return nearbyGone(_that);case LinkEvent_CodeUsed() when codeUsed != null:
return codeUsed(_that);case LinkEvent_CodeLocked() when codeLocked != null:
return codeLocked(_that);case LinkEvent_Outside() when outside != null:
return outside(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( PeerInfo peer)?  connected,TResult Function( PeerInfo peer)?  changed,TResult Function( String fingerprint,  bool lost)?  disconnected,TResult Function( String fingerprint,  int micros)?  rtt,TResult Function( String fingerprint,  String name,  DeviceOs os,  DeviceKind kind,  List<String> addresses)?  nearby,TResult Function( String fingerprint)?  nearbyGone,TResult Function()?  codeUsed,TResult Function()?  codeLocked,TResult Function( OutsideState state)?  outside,required TResult orElse(),}) {final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that.peer);case LinkEvent_Changed() when changed != null:
return changed(_that.peer);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that.fingerprint,_that.lost);case LinkEvent_Rtt() when rtt != null:
return rtt(_that.fingerprint,_that.micros);case LinkEvent_Nearby() when nearby != null:
return nearby(_that.fingerprint,_that.name,_that.os,_that.kind,_that.addresses);case LinkEvent_NearbyGone() when nearbyGone != null:
return nearbyGone(_that.fingerprint);case LinkEvent_CodeUsed() when codeUsed != null:
return codeUsed();case LinkEvent_CodeLocked() when codeLocked != null:
return codeLocked();case LinkEvent_Outside() when outside != null:
return outside(_that.state);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( PeerInfo peer)  connected,required TResult Function( PeerInfo peer)  changed,required TResult Function( String fingerprint,  bool lost)  disconnected,required TResult Function( String fingerprint,  int micros)  rtt,required TResult Function( String fingerprint,  String name,  DeviceOs os,  DeviceKind kind,  List<String> addresses)  nearby,required TResult Function( String fingerprint)  nearbyGone,required TResult Function()  codeUsed,required TResult Function()  codeLocked,required TResult Function( OutsideState state)  outside,}) {final _that = this;
switch (_that) {
case LinkEvent_Connected():
return connected(_that.peer);case LinkEvent_Changed():
return changed(_that.peer);case LinkEvent_Disconnected():
return disconnected(_that.fingerprint,_that.lost);case LinkEvent_Rtt():
return rtt(_that.fingerprint,_that.micros);case LinkEvent_Nearby():
return nearby(_that.fingerprint,_that.name,_that.os,_that.kind,_that.addresses);case LinkEvent_NearbyGone():
return nearbyGone(_that.fingerprint);case LinkEvent_CodeUsed():
return codeUsed();case LinkEvent_CodeLocked():
return codeLocked();case LinkEvent_Outside():
return outside(_that.state);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( PeerInfo peer)?  connected,TResult? Function( PeerInfo peer)?  changed,TResult? Function( String fingerprint,  bool lost)?  disconnected,TResult? Function( String fingerprint,  int micros)?  rtt,TResult? Function( String fingerprint,  String name,  DeviceOs os,  DeviceKind kind,  List<String> addresses)?  nearby,TResult? Function( String fingerprint)?  nearbyGone,TResult? Function()?  codeUsed,TResult? Function()?  codeLocked,TResult? Function( OutsideState state)?  outside,}) {final _that = this;
switch (_that) {
case LinkEvent_Connected() when connected != null:
return connected(_that.peer);case LinkEvent_Changed() when changed != null:
return changed(_that.peer);case LinkEvent_Disconnected() when disconnected != null:
return disconnected(_that.fingerprint,_that.lost);case LinkEvent_Rtt() when rtt != null:
return rtt(_that.fingerprint,_that.micros);case LinkEvent_Nearby() when nearby != null:
return nearby(_that.fingerprint,_that.name,_that.os,_that.kind,_that.addresses);case LinkEvent_NearbyGone() when nearbyGone != null:
return nearbyGone(_that.fingerprint);case LinkEvent_CodeUsed() when codeUsed != null:
return codeUsed();case LinkEvent_CodeLocked() when codeLocked != null:
return codeLocked();case LinkEvent_Outside() when outside != null:
return outside(_that.state);case _:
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


class LinkEvent_Changed extends LinkEvent {
  const LinkEvent_Changed({required this.peer}): super._();
  

 final  PeerInfo peer;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_ChangedCopyWith<LinkEvent_Changed> get copyWith => _$LinkEvent_ChangedCopyWithImpl<LinkEvent_Changed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_Changed&&(identical(other.peer, peer) || other.peer == peer));
}


@override
int get hashCode {
    return Object.hash(runtimeType,peer);
}

@override
String toString() {
    return 'LinkEvent.changed(peer: $peer)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_ChangedCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_ChangedCopyWith(LinkEvent_Changed value, $Res Function(LinkEvent_Changed) _then) = _$LinkEvent_ChangedCopyWithImpl;
@useResult
$Res call({
 PeerInfo peer
});




}
/// @nodoc
class _$LinkEvent_ChangedCopyWithImpl<$Res>
    implements $LinkEvent_ChangedCopyWith<$Res> {
  _$LinkEvent_ChangedCopyWithImpl(this._self, this._then);

  final LinkEvent_Changed _self;
  final $Res Function(LinkEvent_Changed) _then;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? peer = null,}) {
  return _then(LinkEvent_Changed(
peer: null == peer ? _self.peer : peer // ignore: cast_nullable_to_non_nullable
as PeerInfo,
  ));
}


}

/// @nodoc


class LinkEvent_Disconnected extends LinkEvent {
  const LinkEvent_Disconnected({required this.fingerprint, required this.lost}): super._();
  

 final  String fingerprint;
/// Out of reach, rather than ended by one of the two.
 final  bool lost;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_DisconnectedCopyWith<LinkEvent_Disconnected> get copyWith => _$LinkEvent_DisconnectedCopyWithImpl<LinkEvent_Disconnected>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_Disconnected&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint)&&(identical(other.lost, lost) || other.lost == lost));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint,lost);
}

@override
String toString() {
    return 'LinkEvent.disconnected(fingerprint: $fingerprint, lost: $lost)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_DisconnectedCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_DisconnectedCopyWith(LinkEvent_Disconnected value, $Res Function(LinkEvent_Disconnected) _then) = _$LinkEvent_DisconnectedCopyWithImpl;
@useResult
$Res call({
 String fingerprint, bool lost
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
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,Object? lost = null,}) {
  return _then(LinkEvent_Disconnected(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,lost: null == lost ? _self.lost : lost // ignore: cast_nullable_to_non_nullable
as bool,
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

/// @nodoc


class LinkEvent_Nearby extends LinkEvent {
  const LinkEvent_Nearby({required this.fingerprint, required this.name, required this.os, required this.kind, required  List<String> addresses}): _addresses = addresses,super._();
  

 final  String fingerprint;
 final  String name;
 final  DeviceOs os;
 final  DeviceKind kind;
 final  List<String> _addresses;
 List<String> get addresses {
  if (_addresses is EqualUnmodifiableListView) return _addresses;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_addresses);
}


/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_NearbyCopyWith<LinkEvent_Nearby> get copyWith => _$LinkEvent_NearbyCopyWithImpl<LinkEvent_Nearby>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_Nearby&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint)&&(identical(other.name, name) || other.name == name)&&(identical(other.os, os) || other.os == os)&&(identical(other.kind, kind) || other.kind == kind)&&const DeepCollectionEquality().equals(other.addresses, _addresses));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint,name,os,kind,const DeepCollectionEquality().hash(_addresses));
}

@override
String toString() {
    return 'LinkEvent.nearby(fingerprint: $fingerprint, name: $name, os: $os, kind: $kind, addresses: $addresses)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_NearbyCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_NearbyCopyWith(LinkEvent_Nearby value, $Res Function(LinkEvent_Nearby) _then) = _$LinkEvent_NearbyCopyWithImpl;
@useResult
$Res call({
 String fingerprint, String name, DeviceOs os, DeviceKind kind, List<String> addresses
});




}
/// @nodoc
class _$LinkEvent_NearbyCopyWithImpl<$Res>
    implements $LinkEvent_NearbyCopyWith<$Res> {
  _$LinkEvent_NearbyCopyWithImpl(this._self, this._then);

  final LinkEvent_Nearby _self;
  final $Res Function(LinkEvent_Nearby) _then;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,Object? name = null,Object? os = null,Object? kind = null,Object? addresses = null,}) {
  return _then(LinkEvent_Nearby(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,os: null == os ? _self.os : os // ignore: cast_nullable_to_non_nullable
as DeviceOs,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as DeviceKind,addresses: null == addresses ? _self._addresses : addresses // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}

/// @nodoc


class LinkEvent_NearbyGone extends LinkEvent {
  const LinkEvent_NearbyGone({required this.fingerprint}): super._();
  

 final  String fingerprint;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_NearbyGoneCopyWith<LinkEvent_NearbyGone> get copyWith => _$LinkEvent_NearbyGoneCopyWithImpl<LinkEvent_NearbyGone>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_NearbyGone&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint);
}

@override
String toString() {
    return 'LinkEvent.nearbyGone(fingerprint: $fingerprint)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_NearbyGoneCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_NearbyGoneCopyWith(LinkEvent_NearbyGone value, $Res Function(LinkEvent_NearbyGone) _then) = _$LinkEvent_NearbyGoneCopyWithImpl;
@useResult
$Res call({
 String fingerprint
});




}
/// @nodoc
class _$LinkEvent_NearbyGoneCopyWithImpl<$Res>
    implements $LinkEvent_NearbyGoneCopyWith<$Res> {
  _$LinkEvent_NearbyGoneCopyWithImpl(this._self, this._then);

  final LinkEvent_NearbyGone _self;
  final $Res Function(LinkEvent_NearbyGone) _then;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,}) {
  return _then(LinkEvent_NearbyGone(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class LinkEvent_CodeUsed extends LinkEvent {
  const LinkEvent_CodeUsed(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_CodeUsed);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'LinkEvent.codeUsed()';
}


}




/// @nodoc


class LinkEvent_CodeLocked extends LinkEvent {
  const LinkEvent_CodeLocked(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_CodeLocked);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'LinkEvent.codeLocked()';
}


}




/// @nodoc


class LinkEvent_Outside extends LinkEvent {
  const LinkEvent_Outside({required this.state}): super._();
  

 final  OutsideState state;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LinkEvent_OutsideCopyWith<LinkEvent_Outside> get copyWith => _$LinkEvent_OutsideCopyWithImpl<LinkEvent_Outside>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is LinkEvent_Outside&&(identical(other.state, state) || other.state == state));
}


@override
int get hashCode {
    return Object.hash(runtimeType,state);
}

@override
String toString() {
    return 'LinkEvent.outside(state: $state)';
}


}

/// @nodoc
abstract mixin class $LinkEvent_OutsideCopyWith<$Res> implements $LinkEventCopyWith<$Res> {
  factory $LinkEvent_OutsideCopyWith(LinkEvent_Outside value, $Res Function(LinkEvent_Outside) _then) = _$LinkEvent_OutsideCopyWithImpl;
@useResult
$Res call({
 OutsideState state
});




}
/// @nodoc
class _$LinkEvent_OutsideCopyWithImpl<$Res>
    implements $LinkEvent_OutsideCopyWith<$Res> {
  _$LinkEvent_OutsideCopyWithImpl(this._self, this._then);

  final LinkEvent_Outside _self;
  final $Res Function(LinkEvent_Outside) _then;

/// Create a copy of LinkEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? state = null,}) {
  return _then(LinkEvent_Outside(
state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as OutsideState,
  ));
}


}

// dart format on
