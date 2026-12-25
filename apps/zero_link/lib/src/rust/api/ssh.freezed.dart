// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'ssh.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$Return {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Return);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Return()';
}


}

/// @nodoc
class $ReturnCopyWith<$Res>  {
$ReturnCopyWith(Return _, $Res Function(Return) __);
}


/// Adds pattern-matching-related methods to [Return].
extension ReturnPatterns on Return {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( Return_Exact value)?  exact,TResult Function( Return_Partial value)?  partial,TResult Function( Return_Tmux value)?  tmux,TResult Function( Return_Screen value)?  screen,TResult Function( Return_Nothing value)?  nothing,required TResult orElse(),}){
final _that = this;
switch (_that) {
case Return_Exact() when exact != null:
return exact(_that);case Return_Partial() when partial != null:
return partial(_that);case Return_Tmux() when tmux != null:
return tmux(_that);case Return_Screen() when screen != null:
return screen(_that);case Return_Nothing() when nothing != null:
return nothing(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( Return_Exact value)  exact,required TResult Function( Return_Partial value)  partial,required TResult Function( Return_Tmux value)  tmux,required TResult Function( Return_Screen value)  screen,required TResult Function( Return_Nothing value)  nothing,}){
final _that = this;
switch (_that) {
case Return_Exact():
return exact(_that);case Return_Partial():
return partial(_that);case Return_Tmux():
return tmux(_that);case Return_Screen():
return screen(_that);case Return_Nothing():
return nothing(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( Return_Exact value)?  exact,TResult? Function( Return_Partial value)?  partial,TResult? Function( Return_Tmux value)?  tmux,TResult? Function( Return_Screen value)?  screen,TResult? Function( Return_Nothing value)?  nothing,}){
final _that = this;
switch (_that) {
case Return_Exact() when exact != null:
return exact(_that);case Return_Partial() when partial != null:
return partial(_that);case Return_Tmux() when tmux != null:
return tmux(_that);case Return_Screen() when screen != null:
return screen(_that);case Return_Nothing() when nothing != null:
return nothing(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  exact,TResult Function( BigInt field0)?  partial,TResult Function()?  tmux,TResult Function()?  screen,TResult Function()?  nothing,required TResult orElse(),}) {final _that = this;
switch (_that) {
case Return_Exact() when exact != null:
return exact();case Return_Partial() when partial != null:
return partial(_that.field0);case Return_Tmux() when tmux != null:
return tmux();case Return_Screen() when screen != null:
return screen();case Return_Nothing() when nothing != null:
return nothing();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  exact,required TResult Function( BigInt field0)  partial,required TResult Function()  tmux,required TResult Function()  screen,required TResult Function()  nothing,}) {final _that = this;
switch (_that) {
case Return_Exact():
return exact();case Return_Partial():
return partial(_that.field0);case Return_Tmux():
return tmux();case Return_Screen():
return screen();case Return_Nothing():
return nothing();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  exact,TResult? Function( BigInt field0)?  partial,TResult? Function()?  tmux,TResult? Function()?  screen,TResult? Function()?  nothing,}) {final _that = this;
switch (_that) {
case Return_Exact() when exact != null:
return exact();case Return_Partial() when partial != null:
return partial(_that.field0);case Return_Tmux() when tmux != null:
return tmux();case Return_Screen() when screen != null:
return screen();case Return_Nothing() when nothing != null:
return nothing();case _:
  return null;

}
}

}

/// @nodoc


class Return_Exact extends Return {
  const Return_Exact(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Return_Exact);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Return.exact()';
}


}




/// @nodoc


class Return_Partial extends Return {
  const Return_Partial(this.field0): super._();
  

 final  BigInt field0;

/// Create a copy of Return
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$Return_PartialCopyWith<Return_Partial> get copyWith => _$Return_PartialCopyWithImpl<Return_Partial>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Return_Partial&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'Return.partial(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $Return_PartialCopyWith<$Res> implements $ReturnCopyWith<$Res> {
  factory $Return_PartialCopyWith(Return_Partial value, $Res Function(Return_Partial) _then) = _$Return_PartialCopyWithImpl;
@useResult
$Res call({
 BigInt field0
});




}
/// @nodoc
class _$Return_PartialCopyWithImpl<$Res>
    implements $Return_PartialCopyWith<$Res> {
  _$Return_PartialCopyWithImpl(this._self, this._then);

  final Return_Partial _self;
  final $Res Function(Return_Partial) _then;

/// Create a copy of Return
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(Return_Partial(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}


}

/// @nodoc


class Return_Tmux extends Return {
  const Return_Tmux(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Return_Tmux);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Return.tmux()';
}


}




/// @nodoc


class Return_Screen extends Return {
  const Return_Screen(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Return_Screen);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Return.screen()';
}


}




/// @nodoc


class Return_Nothing extends Return {
  const Return_Nothing(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Return_Nothing);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Return.nothing()';
}


}




/// @nodoc
mixin _$Rule {

 int get port;
/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RuleCopyWith<Rule> get copyWith => _$RuleCopyWithImpl<Rule>(this as Rule, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as Rule;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Rule&&(identical(other.port, _this.port) || other.port == _this.port));
}


@override
int get hashCode {
  final _this = this as Rule;
  return Object.hash(runtimeType,_this.port);
}

@override
String toString() {
  final _this = this as Rule;
  return 'Rule(port: ${_this.port})';
}


}

/// @nodoc
abstract mixin class $RuleCopyWith<$Res>  {
  factory $RuleCopyWith(Rule value, $Res Function(Rule) _then) = _$RuleCopyWithImpl;
@useResult
$Res call({
 int port
});




}
/// @nodoc
class _$RuleCopyWithImpl<$Res>
    implements $RuleCopyWith<$Res> {
  _$RuleCopyWithImpl(this._self, this._then);

  final Rule _self;
  final $Res Function(Rule) _then;

/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? port = null,}) {
  return _then(_self.copyWith(
port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [Rule].
extension RulePatterns on Rule {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( Rule_Local value)?  local,TResult Function( Rule_Dynamic value)?  dynamic_,TResult Function( Rule_Remote value)?  remote,required TResult orElse(),}){
final _that = this;
switch (_that) {
case Rule_Local() when local != null:
return local(_that);case Rule_Dynamic() when dynamic_ != null:
return dynamic_(_that);case Rule_Remote() when remote != null:
return remote(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( Rule_Local value)  local,required TResult Function( Rule_Dynamic value)  dynamic_,required TResult Function( Rule_Remote value)  remote,}){
final _that = this;
switch (_that) {
case Rule_Local():
return local(_that);case Rule_Dynamic():
return dynamic_(_that);case Rule_Remote():
return remote(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( Rule_Local value)?  local,TResult? Function( Rule_Dynamic value)?  dynamic_,TResult? Function( Rule_Remote value)?  remote,}){
final _that = this;
switch (_that) {
case Rule_Local() when local != null:
return local(_that);case Rule_Dynamic() when dynamic_ != null:
return dynamic_(_that);case Rule_Remote() when remote != null:
return remote(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( int port,  Address to)?  local,TResult Function( int port)?  dynamic_,TResult Function( int port,  Address to)?  remote,required TResult orElse(),}) {final _that = this;
switch (_that) {
case Rule_Local() when local != null:
return local(_that.port,_that.to);case Rule_Dynamic() when dynamic_ != null:
return dynamic_(_that.port);case Rule_Remote() when remote != null:
return remote(_that.port,_that.to);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( int port,  Address to)  local,required TResult Function( int port)  dynamic_,required TResult Function( int port,  Address to)  remote,}) {final _that = this;
switch (_that) {
case Rule_Local():
return local(_that.port,_that.to);case Rule_Dynamic():
return dynamic_(_that.port);case Rule_Remote():
return remote(_that.port,_that.to);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( int port,  Address to)?  local,TResult? Function( int port)?  dynamic_,TResult? Function( int port,  Address to)?  remote,}) {final _that = this;
switch (_that) {
case Rule_Local() when local != null:
return local(_that.port,_that.to);case Rule_Dynamic() when dynamic_ != null:
return dynamic_(_that.port);case Rule_Remote() when remote != null:
return remote(_that.port,_that.to);case _:
  return null;

}
}

}

/// @nodoc


class Rule_Local extends Rule {
  const Rule_Local({required this.port, required this.to}): super._();
  

@override final  int port;
 final  Address to;

/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$Rule_LocalCopyWith<Rule_Local> get copyWith => _$Rule_LocalCopyWithImpl<Rule_Local>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Rule_Local&&(identical(other.port, port) || other.port == port)&&(identical(other.to, to) || other.to == to));
}


@override
int get hashCode {
    return Object.hash(runtimeType,port,to);
}

@override
String toString() {
    return 'Rule.local(port: $port, to: $to)';
}


}

/// @nodoc
abstract mixin class $Rule_LocalCopyWith<$Res> implements $RuleCopyWith<$Res> {
  factory $Rule_LocalCopyWith(Rule_Local value, $Res Function(Rule_Local) _then) = _$Rule_LocalCopyWithImpl;
@override @useResult
$Res call({
 int port, Address to
});




}
/// @nodoc
class _$Rule_LocalCopyWithImpl<$Res>
    implements $Rule_LocalCopyWith<$Res> {
  _$Rule_LocalCopyWithImpl(this._self, this._then);

  final Rule_Local _self;
  final $Res Function(Rule_Local) _then;

/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? port = null,Object? to = null,}) {
  return _then(Rule_Local(
port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,to: null == to ? _self.to : to // ignore: cast_nullable_to_non_nullable
as Address,
  ));
}


}

/// @nodoc


class Rule_Dynamic extends Rule {
  const Rule_Dynamic({required this.port}): super._();
  

@override final  int port;

/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$Rule_DynamicCopyWith<Rule_Dynamic> get copyWith => _$Rule_DynamicCopyWithImpl<Rule_Dynamic>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Rule_Dynamic&&(identical(other.port, port) || other.port == port));
}


@override
int get hashCode {
    return Object.hash(runtimeType,port);
}

@override
String toString() {
    return 'Rule.dynamic_(port: $port)';
}


}

/// @nodoc
abstract mixin class $Rule_DynamicCopyWith<$Res> implements $RuleCopyWith<$Res> {
  factory $Rule_DynamicCopyWith(Rule_Dynamic value, $Res Function(Rule_Dynamic) _then) = _$Rule_DynamicCopyWithImpl;
@override @useResult
$Res call({
 int port
});




}
/// @nodoc
class _$Rule_DynamicCopyWithImpl<$Res>
    implements $Rule_DynamicCopyWith<$Res> {
  _$Rule_DynamicCopyWithImpl(this._self, this._then);

  final Rule_Dynamic _self;
  final $Res Function(Rule_Dynamic) _then;

/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? port = null,}) {
  return _then(Rule_Dynamic(
port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class Rule_Remote extends Rule {
  const Rule_Remote({required this.port, required this.to}): super._();
  

@override final  int port;
 final  Address to;

/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$Rule_RemoteCopyWith<Rule_Remote> get copyWith => _$Rule_RemoteCopyWithImpl<Rule_Remote>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Rule_Remote&&(identical(other.port, port) || other.port == port)&&(identical(other.to, to) || other.to == to));
}


@override
int get hashCode {
    return Object.hash(runtimeType,port,to);
}

@override
String toString() {
    return 'Rule.remote(port: $port, to: $to)';
}


}

/// @nodoc
abstract mixin class $Rule_RemoteCopyWith<$Res> implements $RuleCopyWith<$Res> {
  factory $Rule_RemoteCopyWith(Rule_Remote value, $Res Function(Rule_Remote) _then) = _$Rule_RemoteCopyWithImpl;
@override @useResult
$Res call({
 int port, Address to
});




}
/// @nodoc
class _$Rule_RemoteCopyWithImpl<$Res>
    implements $Rule_RemoteCopyWith<$Res> {
  _$Rule_RemoteCopyWithImpl(this._self, this._then);

  final Rule_Remote _self;
  final $Res Function(Rule_Remote) _then;

/// Create a copy of Rule
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? port = null,Object? to = null,}) {
  return _then(Rule_Remote(
port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,to: null == to ? _self.to : to // ignore: cast_nullable_to_non_nullable
as Address,
  ));
}


}

/// @nodoc
mixin _$SshEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SshEvent()';
}


}

/// @nodoc
class $SshEventCopyWith<$Res>  {
$SshEventCopyWith(SshEvent _, $Res Function(SshEvent) __);
}


/// Adds pattern-matching-related methods to [SshEvent].
extension SshEventPatterns on SshEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SshEvent_State value)?  state,TResult Function( SshEvent_Output value)?  output,TResult Function( SshEvent_Returned value)?  returned,TResult Function( SshEvent_Forward value)?  forward,TResult Function( SshEvent_System value)?  system,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SshEvent_State() when state != null:
return state(_that);case SshEvent_Output() when output != null:
return output(_that);case SshEvent_Returned() when returned != null:
return returned(_that);case SshEvent_Forward() when forward != null:
return forward(_that);case SshEvent_System() when system != null:
return system(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SshEvent_State value)  state,required TResult Function( SshEvent_Output value)  output,required TResult Function( SshEvent_Returned value)  returned,required TResult Function( SshEvent_Forward value)  forward,required TResult Function( SshEvent_System value)  system,}){
final _that = this;
switch (_that) {
case SshEvent_State():
return state(_that);case SshEvent_Output():
return output(_that);case SshEvent_Returned():
return returned(_that);case SshEvent_Forward():
return forward(_that);case SshEvent_System():
return system(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SshEvent_State value)?  state,TResult? Function( SshEvent_Output value)?  output,TResult? Function( SshEvent_Returned value)?  returned,TResult? Function( SshEvent_Forward value)?  forward,TResult? Function( SshEvent_System value)?  system,}){
final _that = this;
switch (_that) {
case SshEvent_State() when state != null:
return state(_that);case SshEvent_Output() when output != null:
return output(_that);case SshEvent_Returned() when returned != null:
return returned(_that);case SshEvent_Forward() when forward != null:
return forward(_that);case SshEvent_System() when system != null:
return system(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( State state)?  state,TResult Function( Uint8List data)?  output,TResult Function( Return found)?  returned,TResult Function( int? port,  String? error)?  forward,TResult Function( String os)?  system,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SshEvent_State() when state != null:
return state(_that.state);case SshEvent_Output() when output != null:
return output(_that.data);case SshEvent_Returned() when returned != null:
return returned(_that.found);case SshEvent_Forward() when forward != null:
return forward(_that.port,_that.error);case SshEvent_System() when system != null:
return system(_that.os);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( State state)  state,required TResult Function( Uint8List data)  output,required TResult Function( Return found)  returned,required TResult Function( int? port,  String? error)  forward,required TResult Function( String os)  system,}) {final _that = this;
switch (_that) {
case SshEvent_State():
return state(_that.state);case SshEvent_Output():
return output(_that.data);case SshEvent_Returned():
return returned(_that.found);case SshEvent_Forward():
return forward(_that.port,_that.error);case SshEvent_System():
return system(_that.os);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( State state)?  state,TResult? Function( Uint8List data)?  output,TResult? Function( Return found)?  returned,TResult? Function( int? port,  String? error)?  forward,TResult? Function( String os)?  system,}) {final _that = this;
switch (_that) {
case SshEvent_State() when state != null:
return state(_that.state);case SshEvent_Output() when output != null:
return output(_that.data);case SshEvent_Returned() when returned != null:
return returned(_that.found);case SshEvent_Forward() when forward != null:
return forward(_that.port,_that.error);case SshEvent_System() when system != null:
return system(_that.os);case _:
  return null;

}
}

}

/// @nodoc


class SshEvent_State extends SshEvent {
  const SshEvent_State({required this.state}): super._();
  

 final  State state;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshEvent_StateCopyWith<SshEvent_State> get copyWith => _$SshEvent_StateCopyWithImpl<SshEvent_State>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshEvent_State&&(identical(other.state, state) || other.state == state));
}


@override
int get hashCode {
    return Object.hash(runtimeType,state);
}

@override
String toString() {
    return 'SshEvent.state(state: $state)';
}


}

/// @nodoc
abstract mixin class $SshEvent_StateCopyWith<$Res> implements $SshEventCopyWith<$Res> {
  factory $SshEvent_StateCopyWith(SshEvent_State value, $Res Function(SshEvent_State) _then) = _$SshEvent_StateCopyWithImpl;
@useResult
$Res call({
 State state
});


$StateCopyWith<$Res> get state;

}
/// @nodoc
class _$SshEvent_StateCopyWithImpl<$Res>
    implements $SshEvent_StateCopyWith<$Res> {
  _$SshEvent_StateCopyWithImpl(this._self, this._then);

  final SshEvent_State _self;
  final $Res Function(SshEvent_State) _then;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? state = null,}) {
  return _then(SshEvent_State(
state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as State,
  ));
}

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StateCopyWith<$Res> get state {
  
  return $StateCopyWith<$Res>(_self.state, (value) {
    return _then(_self.copyWith(state: value));
  });
}
}

/// @nodoc


class SshEvent_Output extends SshEvent {
  const SshEvent_Output({required this.data}): super._();
  

 final  Uint8List data;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshEvent_OutputCopyWith<SshEvent_Output> get copyWith => _$SshEvent_OutputCopyWithImpl<SshEvent_Output>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshEvent_Output&&const DeepCollectionEquality().equals(other.data, data));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(data));
}

@override
String toString() {
    return 'SshEvent.output(data: $data)';
}


}

/// @nodoc
abstract mixin class $SshEvent_OutputCopyWith<$Res> implements $SshEventCopyWith<$Res> {
  factory $SshEvent_OutputCopyWith(SshEvent_Output value, $Res Function(SshEvent_Output) _then) = _$SshEvent_OutputCopyWithImpl;
@useResult
$Res call({
 Uint8List data
});




}
/// @nodoc
class _$SshEvent_OutputCopyWithImpl<$Res>
    implements $SshEvent_OutputCopyWith<$Res> {
  _$SshEvent_OutputCopyWithImpl(this._self, this._then);

  final SshEvent_Output _self;
  final $Res Function(SshEvent_Output) _then;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? data = null,}) {
  return _then(SshEvent_Output(
data: null == data ? _self.data : data // ignore: cast_nullable_to_non_nullable
as Uint8List,
  ));
}


}

/// @nodoc


class SshEvent_Returned extends SshEvent {
  const SshEvent_Returned({required this.found}): super._();
  

 final  Return found;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshEvent_ReturnedCopyWith<SshEvent_Returned> get copyWith => _$SshEvent_ReturnedCopyWithImpl<SshEvent_Returned>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshEvent_Returned&&(identical(other.found, found) || other.found == found));
}


@override
int get hashCode {
    return Object.hash(runtimeType,found);
}

@override
String toString() {
    return 'SshEvent.returned(found: $found)';
}


}

/// @nodoc
abstract mixin class $SshEvent_ReturnedCopyWith<$Res> implements $SshEventCopyWith<$Res> {
  factory $SshEvent_ReturnedCopyWith(SshEvent_Returned value, $Res Function(SshEvent_Returned) _then) = _$SshEvent_ReturnedCopyWithImpl;
@useResult
$Res call({
 Return found
});


$ReturnCopyWith<$Res> get found;

}
/// @nodoc
class _$SshEvent_ReturnedCopyWithImpl<$Res>
    implements $SshEvent_ReturnedCopyWith<$Res> {
  _$SshEvent_ReturnedCopyWithImpl(this._self, this._then);

  final SshEvent_Returned _self;
  final $Res Function(SshEvent_Returned) _then;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? found = null,}) {
  return _then(SshEvent_Returned(
found: null == found ? _self.found : found // ignore: cast_nullable_to_non_nullable
as Return,
  ));
}

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReturnCopyWith<$Res> get found {
  
  return $ReturnCopyWith<$Res>(_self.found, (value) {
    return _then(_self.copyWith(found: value));
  });
}
}

/// @nodoc


class SshEvent_Forward extends SshEvent {
  const SshEvent_Forward({this.port, this.error}): super._();
  

 final  int? port;
 final  String? error;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshEvent_ForwardCopyWith<SshEvent_Forward> get copyWith => _$SshEvent_ForwardCopyWithImpl<SshEvent_Forward>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshEvent_Forward&&(identical(other.port, port) || other.port == port)&&(identical(other.error, error) || other.error == error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,port,error);
}

@override
String toString() {
    return 'SshEvent.forward(port: $port, error: $error)';
}


}

/// @nodoc
abstract mixin class $SshEvent_ForwardCopyWith<$Res> implements $SshEventCopyWith<$Res> {
  factory $SshEvent_ForwardCopyWith(SshEvent_Forward value, $Res Function(SshEvent_Forward) _then) = _$SshEvent_ForwardCopyWithImpl;
@useResult
$Res call({
 int? port, String? error
});




}
/// @nodoc
class _$SshEvent_ForwardCopyWithImpl<$Res>
    implements $SshEvent_ForwardCopyWith<$Res> {
  _$SshEvent_ForwardCopyWithImpl(this._self, this._then);

  final SshEvent_Forward _self;
  final $Res Function(SshEvent_Forward) _then;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? port = freezed,Object? error = freezed,}) {
  return _then(SshEvent_Forward(
port: freezed == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class SshEvent_System extends SshEvent {
  const SshEvent_System({required this.os}): super._();
  

 final  String os;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshEvent_SystemCopyWith<SshEvent_System> get copyWith => _$SshEvent_SystemCopyWithImpl<SshEvent_System>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshEvent_System&&(identical(other.os, os) || other.os == os));
}


@override
int get hashCode {
    return Object.hash(runtimeType,os);
}

@override
String toString() {
    return 'SshEvent.system(os: $os)';
}


}

/// @nodoc
abstract mixin class $SshEvent_SystemCopyWith<$Res> implements $SshEventCopyWith<$Res> {
  factory $SshEvent_SystemCopyWith(SshEvent_System value, $Res Function(SshEvent_System) _then) = _$SshEvent_SystemCopyWithImpl;
@useResult
$Res call({
 String os
});




}
/// @nodoc
class _$SshEvent_SystemCopyWithImpl<$Res>
    implements $SshEvent_SystemCopyWith<$Res> {
  _$SshEvent_SystemCopyWithImpl(this._self, this._then);

  final SshEvent_System _self;
  final $Res Function(SshEvent_System) _then;

/// Create a copy of SshEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? os = null,}) {
  return _then(SshEvent_System(
os: null == os ? _self.os : os // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$SshPlace {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshPlace);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'SshPlace()';
}


}

/// @nodoc
class $SshPlaceCopyWith<$Res>  {
$SshPlaceCopyWith(SshPlace _, $Res Function(SshPlace) __);
}


/// Adds pattern-matching-related methods to [SshPlace].
extension SshPlacePatterns on SshPlace {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SshPlace_Host value)?  host,TResult Function( SshPlace_Device value)?  device,TResult Function( SshPlace_Typed value)?  typed,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SshPlace_Host() when host != null:
return host(_that);case SshPlace_Device() when device != null:
return device(_that);case SshPlace_Typed() when typed != null:
return typed(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SshPlace_Host value)  host,required TResult Function( SshPlace_Device value)  device,required TResult Function( SshPlace_Typed value)  typed,}){
final _that = this;
switch (_that) {
case SshPlace_Host():
return host(_that);case SshPlace_Device():
return device(_that);case SshPlace_Typed():
return typed(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SshPlace_Host value)?  host,TResult? Function( SshPlace_Device value)?  device,TResult? Function( SshPlace_Typed value)?  typed,}){
final _that = this;
switch (_that) {
case SshPlace_Host() when host != null:
return host(_that);case SshPlace_Device() when device != null:
return device(_that);case SshPlace_Typed() when typed != null:
return typed(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String id)?  host,TResult Function( String fingerprint)?  device,TResult Function( String? user,  Address address)?  typed,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SshPlace_Host() when host != null:
return host(_that.id);case SshPlace_Device() when device != null:
return device(_that.fingerprint);case SshPlace_Typed() when typed != null:
return typed(_that.user,_that.address);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String id)  host,required TResult Function( String fingerprint)  device,required TResult Function( String? user,  Address address)  typed,}) {final _that = this;
switch (_that) {
case SshPlace_Host():
return host(_that.id);case SshPlace_Device():
return device(_that.fingerprint);case SshPlace_Typed():
return typed(_that.user,_that.address);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String id)?  host,TResult? Function( String fingerprint)?  device,TResult? Function( String? user,  Address address)?  typed,}) {final _that = this;
switch (_that) {
case SshPlace_Host() when host != null:
return host(_that.id);case SshPlace_Device() when device != null:
return device(_that.fingerprint);case SshPlace_Typed() when typed != null:
return typed(_that.user,_that.address);case _:
  return null;

}
}

}

/// @nodoc


class SshPlace_Host extends SshPlace {
  const SshPlace_Host({required this.id}): super._();
  

 final  String id;

/// Create a copy of SshPlace
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshPlace_HostCopyWith<SshPlace_Host> get copyWith => _$SshPlace_HostCopyWithImpl<SshPlace_Host>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshPlace_Host&&(identical(other.id, id) || other.id == id));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id);
}

@override
String toString() {
    return 'SshPlace.host(id: $id)';
}


}

/// @nodoc
abstract mixin class $SshPlace_HostCopyWith<$Res> implements $SshPlaceCopyWith<$Res> {
  factory $SshPlace_HostCopyWith(SshPlace_Host value, $Res Function(SshPlace_Host) _then) = _$SshPlace_HostCopyWithImpl;
@useResult
$Res call({
 String id
});




}
/// @nodoc
class _$SshPlace_HostCopyWithImpl<$Res>
    implements $SshPlace_HostCopyWith<$Res> {
  _$SshPlace_HostCopyWithImpl(this._self, this._then);

  final SshPlace_Host _self;
  final $Res Function(SshPlace_Host) _then;

/// Create a copy of SshPlace
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? id = null,}) {
  return _then(SshPlace_Host(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SshPlace_Device extends SshPlace {
  const SshPlace_Device({required this.fingerprint}): super._();
  

 final  String fingerprint;

/// Create a copy of SshPlace
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshPlace_DeviceCopyWith<SshPlace_Device> get copyWith => _$SshPlace_DeviceCopyWithImpl<SshPlace_Device>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshPlace_Device&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fingerprint);
}

@override
String toString() {
    return 'SshPlace.device(fingerprint: $fingerprint)';
}


}

/// @nodoc
abstract mixin class $SshPlace_DeviceCopyWith<$Res> implements $SshPlaceCopyWith<$Res> {
  factory $SshPlace_DeviceCopyWith(SshPlace_Device value, $Res Function(SshPlace_Device) _then) = _$SshPlace_DeviceCopyWithImpl;
@useResult
$Res call({
 String fingerprint
});




}
/// @nodoc
class _$SshPlace_DeviceCopyWithImpl<$Res>
    implements $SshPlace_DeviceCopyWith<$Res> {
  _$SshPlace_DeviceCopyWithImpl(this._self, this._then);

  final SshPlace_Device _self;
  final $Res Function(SshPlace_Device) _then;

/// Create a copy of SshPlace
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fingerprint = null,}) {
  return _then(SshPlace_Device(
fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SshPlace_Typed extends SshPlace {
  const SshPlace_Typed({this.user, required this.address}): super._();
  

 final  String? user;
 final  Address address;

/// Create a copy of SshPlace
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SshPlace_TypedCopyWith<SshPlace_Typed> get copyWith => _$SshPlace_TypedCopyWithImpl<SshPlace_Typed>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SshPlace_Typed&&(identical(other.user, user) || other.user == user)&&(identical(other.address, address) || other.address == address));
}


@override
int get hashCode {
    return Object.hash(runtimeType,user,address);
}

@override
String toString() {
    return 'SshPlace.typed(user: $user, address: $address)';
}


}

/// @nodoc
abstract mixin class $SshPlace_TypedCopyWith<$Res> implements $SshPlaceCopyWith<$Res> {
  factory $SshPlace_TypedCopyWith(SshPlace_Typed value, $Res Function(SshPlace_Typed) _then) = _$SshPlace_TypedCopyWithImpl;
@useResult
$Res call({
 String? user, Address address
});




}
/// @nodoc
class _$SshPlace_TypedCopyWithImpl<$Res>
    implements $SshPlace_TypedCopyWith<$Res> {
  _$SshPlace_TypedCopyWithImpl(this._self, this._then);

  final SshPlace_Typed _self;
  final $Res Function(SshPlace_Typed) _then;

/// Create a copy of SshPlace
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? user = freezed,Object? address = null,}) {
  return _then(SshPlace_Typed(
user: freezed == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as String?,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as Address,
  ));
}


}

/// @nodoc
mixin _$State {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is State);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'State()';
}


}

/// @nodoc
class $StateCopyWith<$Res>  {
$StateCopyWith(State _, $Res Function(State) __);
}


/// Adds pattern-matching-related methods to [State].
extension StatePatterns on State {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( State_Connecting value)?  connecting,TResult Function( State_AskTrust value)?  askTrust,TResult Function( State_AskLogin value)?  askLogin,TResult Function( State_Connected value)?  connected,TResult Function( State_Reconnecting value)?  reconnecting,TResult Function( State_Ended value)?  ended,required TResult orElse(),}){
final _that = this;
switch (_that) {
case State_Connecting() when connecting != null:
return connecting(_that);case State_AskTrust() when askTrust != null:
return askTrust(_that);case State_AskLogin() when askLogin != null:
return askLogin(_that);case State_Connected() when connected != null:
return connected(_that);case State_Reconnecting() when reconnecting != null:
return reconnecting(_that);case State_Ended() when ended != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( State_Connecting value)  connecting,required TResult Function( State_AskTrust value)  askTrust,required TResult Function( State_AskLogin value)  askLogin,required TResult Function( State_Connected value)  connected,required TResult Function( State_Reconnecting value)  reconnecting,required TResult Function( State_Ended value)  ended,}){
final _that = this;
switch (_that) {
case State_Connecting():
return connecting(_that);case State_AskTrust():
return askTrust(_that);case State_AskLogin():
return askLogin(_that);case State_Connected():
return connected(_that);case State_Reconnecting():
return reconnecting(_that);case State_Ended():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( State_Connecting value)?  connecting,TResult? Function( State_AskTrust value)?  askTrust,TResult? Function( State_AskLogin value)?  askLogin,TResult? Function( State_Connected value)?  connected,TResult? Function( State_Reconnecting value)?  reconnecting,TResult? Function( State_Ended value)?  ended,}){
final _that = this;
switch (_that) {
case State_Connecting() when connecting != null:
return connecting(_that);case State_AskTrust() when askTrust != null:
return askTrust(_that);case State_AskLogin() when askLogin != null:
return askLogin(_that);case State_Connected() when connected != null:
return connected(_that);case State_Reconnecting() when reconnecting != null:
return reconnecting(_that);case State_Ended() when ended != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( Address address,  List<String> through)?  connecting,TResult Function( Address address,  String fingerprint,  String? known)?  askTrust,TResult Function( String title,  String instructions,  List<(String, bool,)> questions,  bool wrong)?  askLogin,TResult Function( Address address,  Kept kept,  bool answers)?  connected,TResult Function( int attempt,  BigInt? next)?  reconnecting,TResult Function( int? code,  String? error)?  ended,required TResult orElse(),}) {final _that = this;
switch (_that) {
case State_Connecting() when connecting != null:
return connecting(_that.address,_that.through);case State_AskTrust() when askTrust != null:
return askTrust(_that.address,_that.fingerprint,_that.known);case State_AskLogin() when askLogin != null:
return askLogin(_that.title,_that.instructions,_that.questions,_that.wrong);case State_Connected() when connected != null:
return connected(_that.address,_that.kept,_that.answers);case State_Reconnecting() when reconnecting != null:
return reconnecting(_that.attempt,_that.next);case State_Ended() when ended != null:
return ended(_that.code,_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( Address address,  List<String> through)  connecting,required TResult Function( Address address,  String fingerprint,  String? known)  askTrust,required TResult Function( String title,  String instructions,  List<(String, bool,)> questions,  bool wrong)  askLogin,required TResult Function( Address address,  Kept kept,  bool answers)  connected,required TResult Function( int attempt,  BigInt? next)  reconnecting,required TResult Function( int? code,  String? error)  ended,}) {final _that = this;
switch (_that) {
case State_Connecting():
return connecting(_that.address,_that.through);case State_AskTrust():
return askTrust(_that.address,_that.fingerprint,_that.known);case State_AskLogin():
return askLogin(_that.title,_that.instructions,_that.questions,_that.wrong);case State_Connected():
return connected(_that.address,_that.kept,_that.answers);case State_Reconnecting():
return reconnecting(_that.attempt,_that.next);case State_Ended():
return ended(_that.code,_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( Address address,  List<String> through)?  connecting,TResult? Function( Address address,  String fingerprint,  String? known)?  askTrust,TResult? Function( String title,  String instructions,  List<(String, bool,)> questions,  bool wrong)?  askLogin,TResult? Function( Address address,  Kept kept,  bool answers)?  connected,TResult? Function( int attempt,  BigInt? next)?  reconnecting,TResult? Function( int? code,  String? error)?  ended,}) {final _that = this;
switch (_that) {
case State_Connecting() when connecting != null:
return connecting(_that.address,_that.through);case State_AskTrust() when askTrust != null:
return askTrust(_that.address,_that.fingerprint,_that.known);case State_AskLogin() when askLogin != null:
return askLogin(_that.title,_that.instructions,_that.questions,_that.wrong);case State_Connected() when connected != null:
return connected(_that.address,_that.kept,_that.answers);case State_Reconnecting() when reconnecting != null:
return reconnecting(_that.attempt,_that.next);case State_Ended() when ended != null:
return ended(_that.code,_that.error);case _:
  return null;

}
}

}

/// @nodoc


class State_Connecting extends State {
  const State_Connecting({required this.address, required  List<String> through}): _through = through,super._();
  

 final  Address address;
 final  List<String> _through;
 List<String> get through {
  if (_through is EqualUnmodifiableListView) return _through;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_through);
}


/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$State_ConnectingCopyWith<State_Connecting> get copyWith => _$State_ConnectingCopyWithImpl<State_Connecting>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is State_Connecting&&(identical(other.address, address) || other.address == address)&&const DeepCollectionEquality().equals(other.through, _through));
}


@override
int get hashCode {
    return Object.hash(runtimeType,address,const DeepCollectionEquality().hash(_through));
}

@override
String toString() {
    return 'State.connecting(address: $address, through: $through)';
}


}

/// @nodoc
abstract mixin class $State_ConnectingCopyWith<$Res> implements $StateCopyWith<$Res> {
  factory $State_ConnectingCopyWith(State_Connecting value, $Res Function(State_Connecting) _then) = _$State_ConnectingCopyWithImpl;
@useResult
$Res call({
 Address address, List<String> through
});




}
/// @nodoc
class _$State_ConnectingCopyWithImpl<$Res>
    implements $State_ConnectingCopyWith<$Res> {
  _$State_ConnectingCopyWithImpl(this._self, this._then);

  final State_Connecting _self;
  final $Res Function(State_Connecting) _then;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? address = null,Object? through = null,}) {
  return _then(State_Connecting(
address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as Address,through: null == through ? _self._through : through // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}

/// @nodoc


class State_AskTrust extends State {
  const State_AskTrust({required this.address, required this.fingerprint, this.known}): super._();
  

 final  Address address;
 final  String fingerprint;
 final  String? known;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$State_AskTrustCopyWith<State_AskTrust> get copyWith => _$State_AskTrustCopyWithImpl<State_AskTrust>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is State_AskTrust&&(identical(other.address, address) || other.address == address)&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint)&&(identical(other.known, known) || other.known == known));
}


@override
int get hashCode {
    return Object.hash(runtimeType,address,fingerprint,known);
}

@override
String toString() {
    return 'State.askTrust(address: $address, fingerprint: $fingerprint, known: $known)';
}


}

/// @nodoc
abstract mixin class $State_AskTrustCopyWith<$Res> implements $StateCopyWith<$Res> {
  factory $State_AskTrustCopyWith(State_AskTrust value, $Res Function(State_AskTrust) _then) = _$State_AskTrustCopyWithImpl;
@useResult
$Res call({
 Address address, String fingerprint, String? known
});




}
/// @nodoc
class _$State_AskTrustCopyWithImpl<$Res>
    implements $State_AskTrustCopyWith<$Res> {
  _$State_AskTrustCopyWithImpl(this._self, this._then);

  final State_AskTrust _self;
  final $Res Function(State_AskTrust) _then;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? address = null,Object? fingerprint = null,Object? known = freezed,}) {
  return _then(State_AskTrust(
address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as Address,fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,known: freezed == known ? _self.known : known // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class State_AskLogin extends State {
  const State_AskLogin({required this.title, required this.instructions, required  List<(String, bool,)> questions, required this.wrong}): _questions = questions,super._();
  

 final  String title;
 final  String instructions;
 final  List<(String, bool,)> _questions;
 List<(String, bool,)> get questions {
  if (_questions is EqualUnmodifiableListView) return _questions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_questions);
}

 final  bool wrong;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$State_AskLoginCopyWith<State_AskLogin> get copyWith => _$State_AskLoginCopyWithImpl<State_AskLogin>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is State_AskLogin&&(identical(other.title, title) || other.title == title)&&(identical(other.instructions, instructions) || other.instructions == instructions)&&const DeepCollectionEquality().equals(other.questions, _questions)&&(identical(other.wrong, wrong) || other.wrong == wrong));
}


@override
int get hashCode {
    return Object.hash(runtimeType,title,instructions,const DeepCollectionEquality().hash(_questions),wrong);
}

@override
String toString() {
    return 'State.askLogin(title: $title, instructions: $instructions, questions: $questions, wrong: $wrong)';
}


}

/// @nodoc
abstract mixin class $State_AskLoginCopyWith<$Res> implements $StateCopyWith<$Res> {
  factory $State_AskLoginCopyWith(State_AskLogin value, $Res Function(State_AskLogin) _then) = _$State_AskLoginCopyWithImpl;
@useResult
$Res call({
 String title, String instructions, List<(String, bool,)> questions, bool wrong
});




}
/// @nodoc
class _$State_AskLoginCopyWithImpl<$Res>
    implements $State_AskLoginCopyWith<$Res> {
  _$State_AskLoginCopyWithImpl(this._self, this._then);

  final State_AskLogin _self;
  final $Res Function(State_AskLogin) _then;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? title = null,Object? instructions = null,Object? questions = null,Object? wrong = null,}) {
  return _then(State_AskLogin(
title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,instructions: null == instructions ? _self.instructions : instructions // ignore: cast_nullable_to_non_nullable
as String,questions: null == questions ? _self._questions : questions // ignore: cast_nullable_to_non_nullable
as List<(String, bool,)>,wrong: null == wrong ? _self.wrong : wrong // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class State_Connected extends State {
  const State_Connected({required this.address, required this.kept, required this.answers}): super._();
  

 final  Address address;
 final  Kept kept;
 final  bool answers;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$State_ConnectedCopyWith<State_Connected> get copyWith => _$State_ConnectedCopyWithImpl<State_Connected>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is State_Connected&&(identical(other.address, address) || other.address == address)&&(identical(other.kept, kept) || other.kept == kept)&&(identical(other.answers, answers) || other.answers == answers));
}


@override
int get hashCode {
    return Object.hash(runtimeType,address,kept,answers);
}

@override
String toString() {
    return 'State.connected(address: $address, kept: $kept, answers: $answers)';
}


}

/// @nodoc
abstract mixin class $State_ConnectedCopyWith<$Res> implements $StateCopyWith<$Res> {
  factory $State_ConnectedCopyWith(State_Connected value, $Res Function(State_Connected) _then) = _$State_ConnectedCopyWithImpl;
@useResult
$Res call({
 Address address, Kept kept, bool answers
});




}
/// @nodoc
class _$State_ConnectedCopyWithImpl<$Res>
    implements $State_ConnectedCopyWith<$Res> {
  _$State_ConnectedCopyWithImpl(this._self, this._then);

  final State_Connected _self;
  final $Res Function(State_Connected) _then;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? address = null,Object? kept = null,Object? answers = null,}) {
  return _then(State_Connected(
address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as Address,kept: null == kept ? _self.kept : kept // ignore: cast_nullable_to_non_nullable
as Kept,answers: null == answers ? _self.answers : answers // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class State_Reconnecting extends State {
  const State_Reconnecting({required this.attempt, this.next}): super._();
  

 final  int attempt;
 final  BigInt? next;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$State_ReconnectingCopyWith<State_Reconnecting> get copyWith => _$State_ReconnectingCopyWithImpl<State_Reconnecting>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is State_Reconnecting&&(identical(other.attempt, attempt) || other.attempt == attempt)&&(identical(other.next, next) || other.next == next));
}


@override
int get hashCode {
    return Object.hash(runtimeType,attempt,next);
}

@override
String toString() {
    return 'State.reconnecting(attempt: $attempt, next: $next)';
}


}

/// @nodoc
abstract mixin class $State_ReconnectingCopyWith<$Res> implements $StateCopyWith<$Res> {
  factory $State_ReconnectingCopyWith(State_Reconnecting value, $Res Function(State_Reconnecting) _then) = _$State_ReconnectingCopyWithImpl;
@useResult
$Res call({
 int attempt, BigInt? next
});




}
/// @nodoc
class _$State_ReconnectingCopyWithImpl<$Res>
    implements $State_ReconnectingCopyWith<$Res> {
  _$State_ReconnectingCopyWithImpl(this._self, this._then);

  final State_Reconnecting _self;
  final $Res Function(State_Reconnecting) _then;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? attempt = null,Object? next = freezed,}) {
  return _then(State_Reconnecting(
attempt: null == attempt ? _self.attempt : attempt // ignore: cast_nullable_to_non_nullable
as int,next: freezed == next ? _self.next : next // ignore: cast_nullable_to_non_nullable
as BigInt?,
  ));
}


}

/// @nodoc


class State_Ended extends State {
  const State_Ended({this.code, this.error}): super._();
  

 final  int? code;
 final  String? error;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$State_EndedCopyWith<State_Ended> get copyWith => _$State_EndedCopyWithImpl<State_Ended>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is State_Ended&&(identical(other.code, code) || other.code == code)&&(identical(other.error, error) || other.error == error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,code,error);
}

@override
String toString() {
    return 'State.ended(code: $code, error: $error)';
}


}

/// @nodoc
abstract mixin class $State_EndedCopyWith<$Res> implements $StateCopyWith<$Res> {
  factory $State_EndedCopyWith(State_Ended value, $Res Function(State_Ended) _then) = _$State_EndedCopyWithImpl;
@useResult
$Res call({
 int? code, String? error
});




}
/// @nodoc
class _$State_EndedCopyWithImpl<$Res>
    implements $State_EndedCopyWith<$Res> {
  _$State_EndedCopyWithImpl(this._self, this._then);

  final State_Ended _self;
  final $Res Function(State_Ended) _then;

/// Create a copy of State
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? code = freezed,Object? error = freezed,}) {
  return _then(State_Ended(
code: freezed == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as int?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
