// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'l10n.dart';

// ignore_for_file: type=lint

/// The translations for Thai (`th`).
class L10nTh extends L10n {
  L10nTh([String locale = 'th']) : super(locale);

  @override
  String get starting => 'กำลังเริ่มต้น…';

  @override
  String get startFailed => 'เริ่ม Zero-Link ไม่สำเร็จ';

  @override
  String get tryAgain => 'ลองอีกครั้ง';

  @override
  String get close => 'ปิด';

  @override
  String get cancel => 'ยกเลิก';

  @override
  String get thisComputer => 'คอมพิวเตอร์เครื่องนี้';

  @override
  String get listening => 'รอการเชื่อมต่อที่';

  @override
  String get noNetwork => 'ยังไม่ได้เชื่อมต่อเครือข่าย';

  @override
  String get codeNeedsNetwork =>
      'รหัสจะแสดงเมื่อคอมพิวเตอร์เครื่องนี้เชื่อมต่อเครือข่ายแล้ว';

  @override
  String get pairedDevices => 'อุปกรณ์ที่จับคู่แล้ว';

  @override
  String get noPairedDevices =>
      'ยังไม่มีอุปกรณ์ที่จับคู่ เมื่อโทรศัพท์สแกนรหัสแล้วจะแสดงที่นี่';

  @override
  String get pairPhone => 'จับคู่โทรศัพท์';

  @override
  String get pairPhoneHow =>
      'เปิด Zero-Link บนโทรศัพท์ แตะ “เพิ่มคอมพิวเตอร์” แล้วสแกนรหัสนี้';

  @override
  String get pairingCode => 'คิวอาร์โค้ดสำหรับจับคู่';

  @override
  String codeExpires(String time) {
    return 'หมดอายุใน $time';
  }

  @override
  String get codeFailed => 'สร้างรหัสจับคู่ไม่สำเร็จ';

  @override
  String get newCode => 'สร้างรหัสใหม่';

  @override
  String get copyLink => 'คัดลอกลิงก์';

  @override
  String get linkCopied => 'คัดลอกลิงก์แล้ว';

  @override
  String get pairingLink => 'ลิงก์จับคู่';

  @override
  String get connected => 'เชื่อมต่อแล้ว';

  @override
  String get connecting => 'กำลังเชื่อมต่อ…';

  @override
  String get notConnected => 'ไม่ได้เชื่อมต่อ';

  @override
  String get nearby => 'อยู่ในเครือข่าย ยังไม่ได้เชื่อมต่อ';

  @override
  String get notFound => 'ไม่พบในเครือข่ายนี้';

  @override
  String get measuring => 'กำลังวัด…';

  @override
  String get roundTrip => 'ไป-กลับ';

  @override
  String roundTripSpoken(String time) {
    return 'เวลาไป-กลับ $time มิลลิวินาที';
  }

  @override
  String get connect => 'เชื่อมต่อ';

  @override
  String get disconnect => 'ตัดการเชื่อมต่อ';

  @override
  String get forget => 'เลิกจับคู่';

  @override
  String forgetTitle(String name) {
    return 'เลิกจับคู่กับ $name?';
  }

  @override
  String get forgetBody =>
      'อุปกรณ์จะถูกตัดการเชื่อมต่อ หากต้องการเชื่อมต่ออีกครั้ง ต้องจับคู่ด้วยรหัสใหม่';

  @override
  String get forgetFailed => 'เลิกจับคู่ไม่สำเร็จ';

  @override
  String get codeRefused =>
      'รหัสนี้ถูกใช้ไปแล้วหรือหมดอายุ สร้างรหัสใหม่บนคอมพิวเตอร์ แล้วลองอีกครั้ง';

  @override
  String get unpairedThere =>
      'คอมพิวเตอร์ไม่รู้จักโทรศัพท์เครื่องนี้แล้ว จับคู่ใหม่ด้วยรหัสใหม่';

  @override
  String get versionMismatch =>
      'เวอร์ชันของสองเครื่องใช้ร่วมกันไม่ได้ อัปเดต Zero-Link ทั้งสองเครื่อง';

  @override
  String get noAnswer =>
      'คอมพิวเตอร์ไม่ตอบกลับ ตรวจสอบว่าเปิด Zero-Link บนคอมพิวเตอร์อยู่ และทั้งสองเครื่องอยู่ในเครือข่ายเดียวกัน';

  @override
  String linkFailed(String reason) {
    return 'เกิดข้อผิดพลาด: $reason';
  }

  @override
  String get computers => 'คอมพิวเตอร์';

  @override
  String get addComputer => 'เพิ่มคอมพิวเตอร์';

  @override
  String get emptyTitle => 'เชื่อมคอมพิวเตอร์เครื่องแรก';

  @override
  String get emptyStep1 => 'เปิด Zero-Link บนคอมพิวเตอร์';

  @override
  String get emptyStep2 => 'ให้ทั้งสองเครื่องอยู่ในเครือข่ายเดียวกัน';

  @override
  String get emptyStep3 =>
      'แตะ “เพิ่มคอมพิวเตอร์” แล้วสแกนรหัสบนหน้าจอคอมพิวเตอร์';

  @override
  String get foundNearby => 'พบในเครือข่าย';

  @override
  String get searching => 'กำลังค้นหาคอมพิวเตอร์ในเครือข่ายนี้…';

  @override
  String get searchNone =>
      'คอมพิวเตอร์เครื่องอื่นในเครือข่ายที่เปิด Zero-Link อยู่จะแสดงที่นี่';

  @override
  String get searchFailed =>
      'ค้นหาในเครือข่ายนี้ไม่ได้ แต่ยังเพิ่มคอมพิวเตอร์ด้วยรหัสได้';

  @override
  String get nearbyUnpaired =>
      'ยังไม่ได้จับคู่ สแกนรหัสบนหน้าจอเครื่องนั้นเพื่อจับคู่';

  @override
  String get scanHow => 'เล็งกล้องไปที่รหัสบนหน้าจอคอมพิวเตอร์';

  @override
  String get notOurCode => 'รหัสนี้ไม่ใช่ของ Zero-Link';

  @override
  String get pasteInstead => 'วางลิงก์แทน';

  @override
  String get scanInstead => 'สแกนด้วยกล้อง';

  @override
  String get pasteHow =>
      'กด “คัดลอกลิงก์” บนคอมพิวเตอร์ ส่งมาที่โทรศัพท์เครื่องนี้ แล้ววางที่นี่';

  @override
  String get paste => 'วาง';

  @override
  String get pair => 'จับคู่';

  @override
  String get linkInvalid => 'วางลิงก์ให้ครบ ลิงก์ต้องขึ้นต้นด้วย zerolink://';

  @override
  String get pairing => 'กำลังจับคู่…';

  @override
  String get pairFailed => 'จับคู่ไม่สำเร็จ';

  @override
  String get cameraDenied => 'ยังไม่ได้อนุญาตให้ใช้กล้อง';

  @override
  String get cameraDeniedBody =>
      'อนุญาตให้ Zero-Link ใช้กล้องในการตั้งค่าของโทรศัพท์ หรือวางลิงก์จากคอมพิวเตอร์แทน';

  @override
  String get cameraUnavailable => 'ใช้กล้องไม่ได้';

  @override
  String get cameraUnavailableBody => 'วางลิงก์จากคอมพิวเตอร์แทนได้';

  @override
  String versionBeta(String version) {
    return 'เวอร์ชัน $version Beta';
  }

  @override
  String version(String version) {
    return 'เวอร์ชัน $version';
  }

  @override
  String get versionDev => 'รุ่นสำหรับนักพัฒนา';

  @override
  String get checkUpdate => 'ตรวจหาอัปเดต';

  @override
  String get checkingUpdate => 'กำลังตรวจหา…';

  @override
  String get upToDate => 'เป็นเวอร์ชันล่าสุดแล้ว';

  @override
  String get updateFailed => 'ตรวจหาอัปเดตไม่สำเร็จ';

  @override
  String updateAvailable(String version) {
    return 'มี Zero-Link $version ให้อัปเดต';
  }

  @override
  String get viewRelease => 'ดูรายละเอียด';

  @override
  String get openFailed => 'เปิดเบราว์เซอร์ไม่สำเร็จ';

  @override
  String get licences => 'สัญญาอนุญาต';
}
