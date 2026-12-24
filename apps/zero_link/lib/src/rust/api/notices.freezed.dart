// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'notices.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$NoticeEvent {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NoticeEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'NoticeEvent()';
}


}

/// @nodoc
class $NoticeEventCopyWith<$Res>  {
$NoticeEventCopyWith(NoticeEvent _, $Res Function(NoticeEvent) __);
}


/// Adds pattern-matching-related methods to [NoticeEvent].
extension NoticeEventPatterns on NoticeEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( NoticeEvent_Shown value)?  shown,TResult Function( NoticeEvent_Gone value)?  gone,TResult Function( NoticeEvent_Opened value)?  opened,required TResult orElse(),}){
final _that = this;
switch (_that) {
case NoticeEvent_Shown() when shown != null:
return shown(_that);case NoticeEvent_Gone() when gone != null:
return gone(_that);case NoticeEvent_Opened() when opened != null:
return opened(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( NoticeEvent_Shown value)  shown,required TResult Function( NoticeEvent_Gone value)  gone,required TResult Function( NoticeEvent_Opened value)  opened,}){
final _that = this;
switch (_that) {
case NoticeEvent_Shown():
return shown(_that);case NoticeEvent_Gone():
return gone(_that);case NoticeEvent_Opened():
return opened(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( NoticeEvent_Shown value)?  shown,TResult? Function( NoticeEvent_Gone value)?  gone,TResult? Function( NoticeEvent_Opened value)?  opened,}){
final _that = this;
switch (_that) {
case NoticeEvent_Shown() when shown != null:
return shown(_that);case NoticeEvent_Gone() when gone != null:
return gone(_that);case NoticeEvent_Opened() when opened != null:
return opened(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( NoticeInfo notice)?  shown,TResult Function( String id)?  gone,TResult Function()?  opened,required TResult orElse(),}) {final _that = this;
switch (_that) {
case NoticeEvent_Shown() when shown != null:
return shown(_that.notice);case NoticeEvent_Gone() when gone != null:
return gone(_that.id);case NoticeEvent_Opened() when opened != null:
return opened();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( NoticeInfo notice)  shown,required TResult Function( String id)  gone,required TResult Function()  opened,}) {final _that = this;
switch (_that) {
case NoticeEvent_Shown():
return shown(_that.notice);case NoticeEvent_Gone():
return gone(_that.id);case NoticeEvent_Opened():
return opened();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( NoticeInfo notice)?  shown,TResult? Function( String id)?  gone,TResult? Function()?  opened,}) {final _that = this;
switch (_that) {
case NoticeEvent_Shown() when shown != null:
return shown(_that.notice);case NoticeEvent_Gone() when gone != null:
return gone(_that.id);case NoticeEvent_Opened() when opened != null:
return opened();case _:
  return null;

}
}

}

/// @nodoc


class NoticeEvent_Shown extends NoticeEvent {
  const NoticeEvent_Shown({required this.notice}): super._();
  

 final  NoticeInfo notice;

/// Create a copy of NoticeEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NoticeEvent_ShownCopyWith<NoticeEvent_Shown> get copyWith => _$NoticeEvent_ShownCopyWithImpl<NoticeEvent_Shown>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NoticeEvent_Shown&&(identical(other.notice, notice) || other.notice == notice));
}


@override
int get hashCode {
    return Object.hash(runtimeType,notice);
}

@override
String toString() {
    return 'NoticeEvent.shown(notice: $notice)';
}


}

/// @nodoc
abstract mixin class $NoticeEvent_ShownCopyWith<$Res> implements $NoticeEventCopyWith<$Res> {
  factory $NoticeEvent_ShownCopyWith(NoticeEvent_Shown value, $Res Function(NoticeEvent_Shown) _then) = _$NoticeEvent_ShownCopyWithImpl;
@useResult
$Res call({
 NoticeInfo notice
});




}
/// @nodoc
class _$NoticeEvent_ShownCopyWithImpl<$Res>
    implements $NoticeEvent_ShownCopyWith<$Res> {
  _$NoticeEvent_ShownCopyWithImpl(this._self, this._then);

  final NoticeEvent_Shown _self;
  final $Res Function(NoticeEvent_Shown) _then;

/// Create a copy of NoticeEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? notice = null,}) {
  return _then(NoticeEvent_Shown(
notice: null == notice ? _self.notice : notice // ignore: cast_nullable_to_non_nullable
as NoticeInfo,
  ));
}


}

/// @nodoc


class NoticeEvent_Gone extends NoticeEvent {
  const NoticeEvent_Gone({required this.id}): super._();
  

 final  String id;

/// Create a copy of NoticeEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NoticeEvent_GoneCopyWith<NoticeEvent_Gone> get copyWith => _$NoticeEvent_GoneCopyWithImpl<NoticeEvent_Gone>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NoticeEvent_Gone&&(identical(other.id, id) || other.id == id));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id);
}

@override
String toString() {
    return 'NoticeEvent.gone(id: $id)';
}


}

/// @nodoc
abstract mixin class $NoticeEvent_GoneCopyWith<$Res> implements $NoticeEventCopyWith<$Res> {
  factory $NoticeEvent_GoneCopyWith(NoticeEvent_Gone value, $Res Function(NoticeEvent_Gone) _then) = _$NoticeEvent_GoneCopyWithImpl;
@useResult
$Res call({
 String id
});




}
/// @nodoc
class _$NoticeEvent_GoneCopyWithImpl<$Res>
    implements $NoticeEvent_GoneCopyWith<$Res> {
  _$NoticeEvent_GoneCopyWithImpl(this._self, this._then);

  final NoticeEvent_Gone _self;
  final $Res Function(NoticeEvent_Gone) _then;

/// Create a copy of NoticeEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? id = null,}) {
  return _then(NoticeEvent_Gone(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class NoticeEvent_Opened extends NoticeEvent {
  const NoticeEvent_Opened(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is NoticeEvent_Opened);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'NoticeEvent.opened()';
}


}




// dart format on
