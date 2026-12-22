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
  String get thisDevice => 'เครื่องนี้';

  @override
  String get addressLabel => 'ที่อยู่';

  @override
  String get noNetwork => 'ยังไม่ได้เชื่อมต่อเครือข่าย';

  @override
  String get pairedDevices => 'อุปกรณ์ที่จับคู่แล้ว';

  @override
  String get emptyHow =>
      'ยังไม่มีอุปกรณ์ที่จับคู่ วิธีจับคู่คือให้เครื่องหนึ่งแสดงรหัส แล้วสแกนหรือพิมพ์รหัสนั้นบนอีกเครื่อง เครื่องไหนเป็นฝ่ายแสดงก็ได้';

  @override
  String get foundNearby => 'พบในเครือข่าย';

  @override
  String get searching => 'กำลังค้นหาอุปกรณ์ที่เปิด Zero-Link ในเครือข่ายนี้…';

  @override
  String get searchNone =>
      'อุปกรณ์อื่นในเครือข่ายที่เปิด Zero-Link อยู่จะแสดงที่นี่';

  @override
  String get searchFailed =>
      'ค้นหาในเครือข่ายนี้ไม่ได้ แต่ยังจับคู่ด้วยรหัสได้';

  @override
  String get notPaired => 'ยังไม่ได้จับคู่';

  @override
  String get pair => 'จับคู่';

  @override
  String get pairDevice => 'จับคู่อุปกรณ์';

  @override
  String get onlyOneSide => 'ทำจากเครื่องเดียวพอ แล้วทั้งสองเครื่องจะจับคู่กัน';

  @override
  String get showCode => 'แสดงรหัส';

  @override
  String get enterCode => 'กรอกรหัส';

  @override
  String get scanCode => 'สแกนรหัส';

  @override
  String get showCodeHow => 'ใช้อีกเครื่องสแกนรหัสนี้ หรือพิมพ์ตัวเลข 6 หลัก';

  @override
  String get pairingCode => 'คิวอาร์โค้ดสำหรับจับคู่';

  @override
  String digitsSpoken(String digits) {
    return 'ตัวเลขสำหรับจับคู่: $digits';
  }

  @override
  String get digitsLocked =>
      'ปิดใช้ตัวเลขแล้วเพราะกรอกผิดหลายครั้ง คิวอาร์โค้ดยังใช้ได้ หากต้องการตัวเลขใหม่ ให้กด “สร้างรหัสใหม่”';

  @override
  String codeExpires(String time) {
    return 'หมดอายุใน $time';
  }

  @override
  String get codeFailed => 'สร้างรหัสจับคู่ไม่สำเร็จ';

  @override
  String get codeNeedsNetwork =>
      'รหัสจะแสดงเมื่อเครื่องนี้เชื่อมต่อเครือข่ายแล้ว';

  @override
  String get newCode => 'สร้างรหัสใหม่';

  @override
  String get keepOpen =>
      'เปิดหน้าจอ Zero-Link บนเครื่องนี้ไว้ อุปกรณ์อื่นเชื่อมต่อเข้ามาได้เฉพาะตอนที่แอปเปิดอยู่';

  @override
  String get enterCodeHow =>
      'กด “แสดงรหัส” บนอีกเครื่อง แล้วเลือกเครื่องนั้นที่นี่';

  @override
  String get useAddress => 'ไม่พบเครื่องนั้น? กรอกที่อยู่แทน';

  @override
  String get useAddressHow =>
      'กด “แสดงรหัส” บนอีกเครื่อง แล้วพิมพ์ที่อยู่และตัวเลขที่เครื่องนั้นแสดง';

  @override
  String get addressWithDigits =>
      'ถ้าอีกเครื่องไม่พบเครื่องนี้ ให้พิมพ์ที่อยู่นี้ด้วย';

  @override
  String get enterCodeHowWide =>
      'กด “แสดงรหัส” บนอีกเครื่อง แล้วเลือกเครื่องนั้นจาก “พบในเครือข่าย”';

  @override
  String typeDigitsFrom(String name) {
    return 'พิมพ์ตัวเลข 6 หลักที่แสดงบน $name';
  }

  @override
  String get openShowCode =>
      'ถ้ายังไม่เห็นตัวเลข ให้กด “แสดงรหัส” บนเครื่องนั้น';

  @override
  String get chooseOther => 'เลือกเครื่องอื่น';

  @override
  String get ipAddress => 'ที่อยู่ (IP:พอร์ต)';

  @override
  String get ipAddressHint => 'แสดงอยู่กับตัวเลขบนอีกเครื่อง';

  @override
  String get ipAddressInvalid => 'พิมพ์ที่อยู่แบบ 192.168.1.20:53124';

  @override
  String get portMissing =>
      'ยังไม่มีพอร์ต พิมพ์เครื่องหมาย : และตัวเลขที่ตามหลังด้วย แต่ละเครื่องใช้เลขไม่เหมือนกัน';

  @override
  String get sixDigits => 'ตัวเลข 6 หลัก';

  @override
  String get digitsMissing => 'พิมพ์ตัวเลขให้ครบ 6 หลัก';

  @override
  String get connected => 'เชื่อมต่อแล้ว';

  @override
  String get connecting => 'กำลังเชื่อมต่อ…';

  @override
  String get nearby => 'อยู่ในเครือข่าย ยังไม่ได้เชื่อมต่อ';

  @override
  String get notFound => 'ไม่พบในเครือข่ายนี้';

  @override
  String get connectsToUs =>
      'ไม่ได้เชื่อมต่อ เครื่องนั้นจะเป็นฝ่ายเชื่อมต่อเข้ามา';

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
  String get wrongDigits =>
      'ตัวเลขไม่ถูกต้อง ดูที่หน้าจออีกเครื่องแล้วพิมพ์ใหม่';

  @override
  String get lockedThere =>
      'กรอกผิดหลายครั้งเกินไป กด “สร้างรหัสใหม่” บนอีกเครื่อง แล้วพิมพ์ตัวเลขชุดใหม่';

  @override
  String get codeRefused =>
      'รหัสนี้ถูกใช้ไปแล้วหรือหมดอายุ สร้างรหัสใหม่บนอีกเครื่อง แล้วลองอีกครั้ง';

  @override
  String get unpairedThere =>
      'อีกเครื่องไม่รู้จักเครื่องนี้แล้ว ให้จับคู่ใหม่ด้วยรหัสใหม่';

  @override
  String get versionMismatch =>
      'เวอร์ชันของสองเครื่องใช้ร่วมกันไม่ได้ อัปเดต Zero-Link ทั้งสองเครื่อง';

  @override
  String get wrongDevice =>
      'อุปกรณ์ที่ตอบกลับไม่ใช่เครื่องที่จับคู่ไว้ ให้จับคู่ใหม่ด้วยรหัสใหม่';

  @override
  String get unreachable =>
      'ไปไม่ถึงอีกเครื่องจากเครือข่ายนี้ ลองตรวจสอบดังนี้';

  @override
  String get ownDevice =>
      'นั่นคือเครื่องนี้เอง ใช้รหัสหรือที่อยู่ของอีกเครื่อง';

  @override
  String get noAddress =>
      'ยังไม่รู้ที่อยู่ของอีกเครื่อง เปิด Zero-Link บนเครื่องนั้นเพื่อให้ค้นหาเจอ หรือจับคู่ใหม่';

  @override
  String get notOpen =>
      'อีกเครื่องไม่ได้เปิด Zero-Link อยู่ เปิดบนเครื่องนั้นแล้วลองอีกครั้ง';

  @override
  String get cannotConnect => 'เชื่อมต่อกับอีกเครื่องไม่สำเร็จ';

  @override
  String get closedThere => 'อีกเครื่องปิดการเชื่อมต่อ';

  @override
  String get refusedThere => 'อีกเครื่องรับการเชื่อมต่อไม่ได้ ลองอีกครั้ง';

  @override
  String get unpairedHere =>
      'อุปกรณ์นี้ไม่ได้จับคู่ไว้แล้ว ให้จับคู่ใหม่ด้วยรหัสใหม่';

  @override
  String get cannotHost => 'เครื่องนี้เปิดรับการเชื่อมต่อไม่สำเร็จ';

  @override
  String get dataError =>
      'อ่านหรือบันทึกข้อมูลของ Zero-Link บนเครื่องนี้ไม่สำเร็จ';

  @override
  String linkFailed(String reason) {
    return 'เกิดข้อผิดพลาด: $reason';
  }

  @override
  String get noAnswer => 'อีกเครื่องไม่ตอบกลับ ลองตรวจสอบดังนี้';

  @override
  String get noAnswerOpen =>
      'เปิด Zero-Link บนเครื่องนั้นอยู่ ถ้าเป็นโทรศัพท์หรือแท็บเล็ตต้องเปิดค้างไว้บนหน้าจอ';

  @override
  String get noAnswerFirewall =>
      'ถ้าเป็น Windows ไฟร์วอลล์ต้องอนุญาต Zero-Link แล้ว ถ้ายัง ในแอปบนเครื่องนั้นจะมีปุ่ม “อนุญาต”';

  @override
  String get noAnswerWifi =>
      'ทั้งสองเครื่องอยู่ในเครือข่ายเดียวกัน และไม่ใช่ Wi-Fi สำหรับแขก';

  @override
  String get localNetworkSetting =>
      'เปิดสวิตช์ Zero-Link ไว้ใน การตั้งค่า > ความเป็นส่วนตัวและความปลอดภัย > เครือข่ายท้องถิ่น';

  @override
  String get notStarted => 'Zero-Link ทำงานไม่สมบูรณ์ ปิดแล้วเปิดใหม่อีกครั้ง';

  @override
  String get noAnswerVpn => 'ปิด VPN ทั้งสองเครื่อง';

  @override
  String get scanHow => 'เล็งกล้องไปที่รหัสบนหน้าจออีกเครื่อง';

  @override
  String get notOurCode => 'รหัสนี้ไม่ใช่ของ Zero-Link';

  @override
  String get enterInstead => 'พิมพ์ตัวเลข 6 หลักแทน';

  @override
  String get scanInstead => 'สแกนด้วยกล้อง';

  @override
  String get pairing => 'กำลังจับคู่…';

  @override
  String get pairFailed => 'จับคู่ไม่สำเร็จ';

  @override
  String get cameraDenied => 'ยังไม่ได้อนุญาตให้ใช้กล้อง';

  @override
  String get cameraDeniedBody =>
      'อนุญาตให้ Zero-Link ใช้กล้องในการตั้งค่าของเครื่องนี้ หรือพิมพ์ตัวเลข 6 หลักแทน';

  @override
  String get cameraUnavailable => 'ใช้กล้องไม่ได้';

  @override
  String get cameraUnavailableBody => 'พิมพ์ตัวเลข 6 หลักแทนได้';

  @override
  String get firewallBlocked =>
      'ไฟร์วอลล์ของ Windows อาจบล็อกไม่ให้อุปกรณ์อื่นเชื่อมต่อมาที่พีซีเครื่องนี้';

  @override
  String get firewallWhat =>
      'ปุ่ม “อนุญาต” จะเปิดไฟร์วอลล์ให้แอปนี้เท่านั้น และเฉพาะในเครือข่ายภายใน';

  @override
  String get firewallAllow => 'อนุญาต';

  @override
  String get firewallAsking => 'กำลังรอ Windows…';

  @override
  String get firewallAllowed =>
      'ไฟร์วอลล์ของ Windows อนุญาต Zero-Link แล้ว อุปกรณ์อื่นเชื่อมต่อมาที่พีซีเครื่องนี้ได้';

  @override
  String get firewallRefused =>
      'ยังไม่มีการเปลี่ยนแปลง ไฟร์วอลล์จึงอาจยังบล็อกพีซีเครื่องนี้อยู่ ต้องให้ผู้ดูแลระบบอนุมัติใน Windows';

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
