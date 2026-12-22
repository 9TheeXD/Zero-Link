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
  String get startFailed => 'เริ่ม Zero Link ไม่สำเร็จ';

  @override
  String get tryAgain => 'ลองอีกครั้ง';

  @override
  String get close => 'ปิด';

  @override
  String get cancel => 'ยกเลิก';

  @override
  String get thisDevice => 'เครื่องนี้';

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
  String get searching => 'กำลังค้นหาอุปกรณ์ที่เปิด Zero Link ในเครือข่ายนี้…';

  @override
  String get searchNone =>
      'อุปกรณ์อื่นในเครือข่ายที่เปิด Zero Link อยู่จะแสดงที่นี่';

  @override
  String get searchFailed =>
      'ค้นหาในเครือข่ายนี้ไม่ได้ แต่ยังจับคู่ด้วยรหัสได้';

  @override
  String get pair => 'จับคู่';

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
      'เปิดหน้าจอ Zero Link บนเครื่องนี้ไว้ อุปกรณ์อื่นเชื่อมต่อเข้ามาได้เฉพาะตอนที่แอปเปิดอยู่';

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
      'เวอร์ชันของสองเครื่องใช้ร่วมกันไม่ได้ อัปเดต Zero Link ทั้งสองเครื่อง';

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
      'ยังไม่รู้ที่อยู่ของอีกเครื่อง เปิด Zero Link บนเครื่องนั้นเพื่อให้ค้นหาเจอ หรือจับคู่ใหม่';

  @override
  String get notOpen =>
      'อีกเครื่องไม่ได้เปิด Zero Link อยู่ เปิดบนเครื่องนั้นแล้วลองอีกครั้ง';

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
      'อ่านหรือบันทึกข้อมูลของ Zero Link บนเครื่องนี้ไม่สำเร็จ';

  @override
  String linkFailed(String reason) {
    return 'เกิดข้อผิดพลาด: $reason';
  }

  @override
  String get noAnswer => 'อีกเครื่องไม่ตอบกลับ ลองตรวจสอบดังนี้';

  @override
  String get noAnswerOpen =>
      'เปิด Zero Link บนเครื่องนั้นอยู่ ถ้าเป็นโทรศัพท์หรือแท็บเล็ตต้องเปิดค้างไว้บนหน้าจอ';

  @override
  String get noAnswerFirewall =>
      'ถ้าเป็น Windows ไฟร์วอลล์ต้องอนุญาต Zero Link แล้ว ถ้ายัง ในแอปบนเครื่องนั้นจะมีปุ่ม “อนุญาต”';

  @override
  String get noAnswerWifi =>
      'ทั้งสองเครื่องอยู่ในเครือข่ายเดียวกัน และไม่ใช่ Wi-Fi สำหรับแขก';

  @override
  String get localNetworkSetting =>
      'เปิดสวิตช์ Zero Link ไว้ใน การตั้งค่า > ความเป็นส่วนตัวและความปลอดภัย > เครือข่ายท้องถิ่น';

  @override
  String get notStarted => 'Zero Link ทำงานไม่สมบูรณ์ ปิดแล้วเปิดใหม่อีกครั้ง';

  @override
  String get noAnswerVpn => 'ปิด VPN ทั้งสองเครื่อง';

  @override
  String get scanHow => 'เล็งกล้องไปที่รหัสบนหน้าจออีกเครื่อง';

  @override
  String get notOurCode => 'รหัสนี้ไม่ใช่ของ Zero Link';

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
      'อนุญาตให้ Zero Link ใช้กล้องในการตั้งค่าของเครื่องนี้ หรือพิมพ์ตัวเลข 6 หลักแทน';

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
      'ไฟร์วอลล์ของ Windows อนุญาต Zero Link แล้ว อุปกรณ์อื่นเชื่อมต่อมาที่พีซีเครื่องนี้ได้';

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
  String get updateNow => 'อัปเดตเลย';

  @override
  String updateDownloading(int percent) {
    return 'กำลังโหลด $percent%';
  }

  @override
  String get updateInstallFailed =>
      'ติดตั้งอัปเดตไม่สำเร็จ โหลดเองได้จากหน้ารุ่นใหม่';

  @override
  String updateAvailable(String version) {
    return 'มี Zero Link $version ให้อัปเดต';
  }

  @override
  String get viewRelease => 'ดูรายละเอียด';

  @override
  String get openFailed => 'เปิดเบราว์เซอร์ไม่สำเร็จ';

  @override
  String get licences => 'สัญญาอนุญาต';

  @override
  String get devices => 'อุปกรณ์';

  @override
  String get hosts => 'โฮสต์';

  @override
  String get files => 'ไฟล์';

  @override
  String get forwarding => 'ส่งต่อพอร์ต';

  @override
  String get snippets => 'คำสั่งที่บันทึก';

  @override
  String get keychain => 'กุญแจ';

  @override
  String get settings => 'การตั้งค่า';

  @override
  String get more => 'เพิ่มเติม';

  @override
  String get search => 'ค้นหา';

  @override
  String get paletteHint => 'ค้นหาอุปกรณ์ การตั้งค่า และคำสั่งต่างๆ';

  @override
  String get paletteHintSsh => 'ค้นหา หรือพิมพ์ user@host เพื่อเชื่อมต่อ';

  @override
  String get nothingFound => 'ไม่พบรายการ';

  @override
  String get goTo => 'ไปที่';

  @override
  String connectTo(String target) {
    return 'เชื่อมต่อไปที่ $target';
  }

  @override
  String closeSession(String name) {
    return 'ปิด $name';
  }

  @override
  String get notConnected => 'ยังไม่ได้เชื่อมต่อ';

  @override
  String get connectFailed => 'เชื่อมต่อไม่สำเร็จ';

  @override
  String get hostSearch => 'ค้นหาโฮสต์ หรือพิมพ์ user@host';

  @override
  String get hostPressEnter => 'กด Enter เพื่อเชื่อมต่อ';

  @override
  String get newHost => 'เพิ่มโฮสต์';

  @override
  String get groups => 'กลุ่ม';

  @override
  String hostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count โฮสต์',
    );
    return '$_temp0';
  }

  @override
  String sessionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count เซสชัน',
    );
    return '$_temp0';
  }

  @override
  String get hostsEmpty =>
      'ยังไม่มีโฮสต์ โฮสต์คือเซิร์ฟเวอร์ที่เชื่อมต่อผ่าน SSH บันทึกไว้ครั้งเดียว แล้วแตะเปิดได้ทันที';

  @override
  String get filesEmpty =>
      'เปิดดูและคัดลอกไฟล์บนเซิร์ฟเวอร์หรืออุปกรณ์ที่ลิงก์ไว้';

  @override
  String get forwardingEmpty =>
      'เข้าถึงฐานข้อมูล เว็บ หรืออะไรก็ตามที่อยู่หลังเซิร์ฟเวอร์ เหมือนทำงานอยู่บนเครื่องนี้';

  @override
  String get snippetsEmpty =>
      'ยังไม่มีคำสั่งที่บันทึก บันทึกคำสั่งที่ใช้บ่อย แล้วสั่งบนโฮสต์ไหนก็ได้';

  @override
  String get keychainEmpty =>
      'ยังไม่มีกุญแจ กุญแจและรหัสผ่านที่บันทึกไว้ที่นี่จะถูกเข้ารหัส และจะไม่แสดงให้เห็นอีก';

  @override
  String get language => 'ภาษา';

  @override
  String get appearance => 'ธีม';

  @override
  String get likeSystem => 'ตามระบบ';

  @override
  String get themeLight => 'สว่าง';

  @override
  String get themeDark => 'มืด';

  @override
  String permissionsTitle(String name) {
    return 'สิ่งที่ $name ทำบนเครื่องนี้ได้';
  }

  @override
  String get permissionsHow =>
      'เปิดเฉพาะที่ต้องใช้ เมื่อปิด อีกเครื่องจะใช้ต่อไม่ได้ทันที';

  @override
  String get permissionNotSaved =>
      'มีผลแล้ว แต่บันทึกไม่สำเร็จ เมื่อเปิดแอปใหม่จะกลับเป็นเหมือนเดิม';

  @override
  String get viewTitle => 'ดูหน้าจอนี้';

  @override
  String get viewWhat =>
      'เห็นทุกอย่างบนหน้าจอ รวมถึงข้อความและรหัสผ่านที่แสดงขึ้นมา';

  @override
  String get controlTitle => 'ควบคุมเครื่องนี้';

  @override
  String get controlWhat => 'ใช้เมาส์และพิมพ์ได้ เหมือนนั่งอยู่หน้าเครื่อง';

  @override
  String get terminalTitle => 'เปิดเทอร์มินัล';

  @override
  String get terminalWhat => 'สั่งคำสั่งใดก็ได้ด้วยบัญชีของคุณ โดยไม่ถามก่อน';

  @override
  String get filesTitle => 'ใช้ไฟล์';

  @override
  String get filesWhat => 'อ่าน แก้ไข และลบไฟล์ทุกไฟล์ที่บัญชีของคุณเข้าถึงได้';

  @override
  String get forwardTitle => 'ใช้เครือข่ายผ่านเครื่องนี้';

  @override
  String get forwardWhat =>
      'เชื่อมต่อกับบริการบนเครื่องนี้ และในเครือข่ายที่เครื่องนี้เข้าถึงได้';

  @override
  String allowsYou(String name, String what) {
    return '$name อนุญาตให้เครื่องนี้: $what';
  }

  @override
  String allowsNothing(String name) {
    return '$name ยังไม่ได้เปิดสิทธิ์ใดให้เครื่องนี้';
  }

  @override
  String get mayView => 'ดูหน้าจอ';

  @override
  String get mayControl => 'ควบคุม';

  @override
  String get mayTerminal => 'เปิดเทอร์มินัล';

  @override
  String get mayFiles => 'ใช้ไฟล์';

  @override
  String get mayForward => 'ใช้เครือข่าย';

  @override
  String get back => 'ย้อนกลับ';

  @override
  String get copy => 'คัดลอก';

  @override
  String get paste => 'วาง';

  @override
  String get done => 'เสร็จ';

  @override
  String get next => 'ต่อไป';

  @override
  String get save => 'บันทึก';

  @override
  String get saveAndConnect => 'บันทึกและเชื่อมต่อ';

  @override
  String get saveFailed => 'บันทึกลงเครื่องไม่สำเร็จ ยังไม่มีการเปลี่ยนแปลง';

  @override
  String get delete => 'ลบ';

  @override
  String get remove => 'เอาออก';

  @override
  String get moveUp => 'เลื่อนขึ้น';

  @override
  String get none => 'ไม่มี';

  @override
  String get name => 'ชื่อ';

  @override
  String get nameOptional => 'ชื่อ (ไม่ใส่ก็ได้)';

  @override
  String get nameMissing => 'พิมพ์ชื่อ';

  @override
  String get newGroup => 'เพิ่มกลุ่ม';

  @override
  String get editHost => 'แก้ไขโฮสต์';

  @override
  String get editGroup => 'แก้ไขกลุ่ม';

  @override
  String edit(String name) {
    return 'แก้ไข $name';
  }

  @override
  String get group => 'กลุ่ม';

  @override
  String get groupHow =>
      'โฮสต์ในกลุ่มนี้จะใช้ค่าที่ตั้งไว้ที่นี่ เว้นแต่จะตั้งค่าของตัวเอง';

  @override
  String get hostAddress => 'ที่อยู่';

  @override
  String hostAddressNext(String number) {
    return 'ที่อยู่ที่ $number';
  }

  @override
  String get hostAddressHint =>
      'ชื่อหรือ IP ถ้าพอร์ตไม่ใช่ 22 ให้ใส่ :พอร์ต ต่อท้าย';

  @override
  String get hostAddressInvalid =>
      'พิมพ์ที่อยู่แบบ server.example.com หรือ 10.0.0.5:2222';

  @override
  String get addAddress => 'เพิ่มที่อยู่สำรอง';

  @override
  String get userName => 'ชื่อผู้ใช้';

  @override
  String get password => 'รหัสผ่าน';

  @override
  String get passwordSaved => 'บันทึกไว้แล้ว พิมพ์ใหม่เพื่อเปลี่ยน';

  @override
  String get passwordGoes => 'จะถูกลบเมื่อกดบันทึก';

  @override
  String get passwordRemove => 'ลบรหัสผ่านที่บันทึกไว้';

  @override
  String get passwordHidden => 'บันทึกไว้แล้ว';

  @override
  String get passwordAsked => 'เว้นว่างไว้ แล้วระบบจะถามตอนเชื่อมต่อ';

  @override
  String inheritedFrom(String group, String value) {
    return 'จาก $group: $value';
  }

  @override
  String get key => 'กุญแจ';

  @override
  String get tags => 'แท็ก';

  @override
  String get tagsHow => 'คั่นด้วยเครื่องหมายจุลภาค';

  @override
  String get moreSettings => 'การตั้งค่าเพิ่มเติม';

  @override
  String get jump => 'เชื่อมผ่านโฮสต์อื่น';

  @override
  String get jumpHow => 'สำหรับเซิร์ฟเวอร์ที่ต้องเข้าผ่านเครื่องอื่นก่อน';

  @override
  String get jumpNext => 'แล้วผ่านโฮสต์ต่อไป';

  @override
  String jumpStep(String number, String name) {
    return '$number. $name';
  }

  @override
  String get proxy => 'พร็อกซี';

  @override
  String get proxyAddress => 'ที่อยู่พร็อกซี (โฮสต์:พอร์ต)';

  @override
  String get startup => 'คำสั่งที่รันหลังเชื่อมต่อ';

  @override
  String get startupHow => 'เช่น cd /srv/app';

  @override
  String get keeper => 'ให้โปรแกรมทำงานต่อเมื่อหลุด';

  @override
  String get keeperHow =>
      'ถ้าการเชื่อมต่อหลุด tmux หรือ screen บนเซิร์ฟเวอร์จะช่วยให้โปรแกรมทำงานต่อ Zero Link จะใช้เฉพาะเมื่อมีติดตั้งอยู่แล้ว';

  @override
  String get keeperAuto => 'ใช้ตัวที่มีอยู่';

  @override
  String deleteTitle(String name) {
    return 'ลบ $name?';
  }

  @override
  String get deleteHostBody =>
      'รหัสผ่านที่บันทึกไว้จะถูกลบด้วย แต่ไม่มีอะไรเปลี่ยนบนเซิร์ฟเวอร์';

  @override
  String get deleteGroupBody =>
      'โฮสต์ในกลุ่มจะยังอยู่และย้ายขึ้นไปหนึ่งชั้น แต่จะไม่ได้ใช้ค่าที่กลุ่มนี้ตั้งไว้อีก';

  @override
  String get sessions => 'เซสชัน';

  @override
  String get newSession => 'เปิดเซสชันใหม่';

  @override
  String get split => 'แบ่งหน้าจอ';

  @override
  String splitNew(String name) {
    return 'เปิดเซสชันใหม่บน $name';
  }

  @override
  String get needsYou => 'รอคุณตอบ';

  @override
  String get reconnect => 'เชื่อมต่อใหม่';

  @override
  String get reconnecting => 'กำลังเชื่อมต่อใหม่';

  @override
  String get tryNow => 'ลองเลย';

  @override
  String sshConnecting(String address) {
    return 'กำลังเชื่อมต่อไปที่ $address…';
  }

  @override
  String sshConnectingVia(String address, String hosts) {
    return 'กำลังเชื่อมต่อไปที่ $address ผ่าน $hosts…';
  }

  @override
  String sshReconnectingNow(int count) {
    return 'กำลังเชื่อมต่อใหม่ ครั้งที่ $count…';
  }

  @override
  String sshReconnectingIn(int count, int seconds) {
    return 'เชื่อมต่อใหม่ครั้งที่ $count ในอีก $seconds วินาที';
  }

  @override
  String get sshEnded => 'เซสชันจบแล้ว';

  @override
  String sshEndedCode(String code) {
    return 'เซสชันจบด้วยรหัส $code';
  }

  @override
  String get sshAsks => 'เซิร์ฟเวอร์ถามว่า';

  @override
  String get sshNoAddress => 'ไม่พบที่อยู่ของชื่อนี้ ตรวจตัวสะกดและเครือข่าย';

  @override
  String get sshNoAnswer =>
      'เซิร์ฟเวอร์ไม่ตอบกลับ เครื่องอาจปิดอยู่หรือมีไฟร์วอลล์กั้น';

  @override
  String get sshNotListening =>
      'เครื่องนั้นตอบกลับ แต่ไม่มี SSH รออยู่ที่พอร์ตนี้';

  @override
  String get sshCannotConnect => 'เชื่อมต่อกับเซิร์ฟเวอร์ไม่สำเร็จ';

  @override
  String get sshLoginRefused =>
      'เซิร์ฟเวอร์ไม่ให้เข้าระบบ ตรวจชื่อผู้ใช้ และรหัสผ่านหรือกุญแจ';

  @override
  String get sshClosed => 'เซิร์ฟเวอร์ปิดการเชื่อมต่อ';

  @override
  String get sshBadKey => 'ไฟล์นี้ไม่ใช่กุญแจส่วนตัวที่ Zero Link อ่านได้';

  @override
  String get sshKeyLocked => 'กุญแจนี้ต้องใช้รหัสผ่านของกุญแจ';

  @override
  String get sshBadPassphrase => 'รหัสผ่านของกุญแจไม่ถูกต้อง';

  @override
  String trustNew(String address) {
    return 'เชื่อมต่อกับ $address เป็นครั้งแรก';
  }

  @override
  String get trustNewWhy =>
      'เทียบลายนิ้วมือนี้กับของผู้ดูแลเซิร์ฟเวอร์ ถ้าตรงกันแปลว่ากำลังคุยกับเครื่องที่ถูกต้อง';

  @override
  String get trustKey => 'ลายนิ้วมือ';

  @override
  String get trustAccept => 'เชื่อถือและเชื่อมต่อ';

  @override
  String trustChanged(String address) {
    return 'กุญแจของ $address เปลี่ยนไป';
  }

  @override
  String get trustChangedWhy =>
      'เกิดขึ้นได้เมื่อติดตั้งเซิร์ฟเวอร์ใหม่ หรือเมื่อมีคนดักอยู่ตรงกลางและอ่านสิ่งที่คุณพิมพ์ ถามผู้ดูแลเซิร์ฟเวอร์ก่อนไปต่อ';

  @override
  String get trustBefore => 'ที่รู้จักมาก่อน';

  @override
  String get trustNow => 'ที่แสดงตอนนี้';

  @override
  String get trustRefuse => 'ไม่เชื่อมต่อ';

  @override
  String get trustReplace => 'เปลี่ยนกุญแจและเชื่อมต่อ';

  @override
  String get resumedPartial =>
      'เชื่อมต่อแล้ว โปรแกรมทำงานต่อเนื่อง แต่ข้อความบางส่วนระหว่างนั้นหายไป';

  @override
  String resumedIn(String keeper) {
    return 'เชื่อมต่อแล้ว โปรแกรมยังทำงานอยู่ใน $keeper';
  }

  @override
  String get resumedNone =>
      'เชื่อมต่อด้วยเชลล์ใหม่ โปรแกรมที่ทำงานอยู่ก่อนหน้านี้จบไปแล้ว';

  @override
  String get pasteTitle => 'วางข้อความนี้?';

  @override
  String pasteLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'วาง $count บรรทัด?',
    );
    return '$_temp0';
  }

  @override
  String get pasteBody => 'แต่ละบรรทัดอาจถูกรันเป็นคำสั่งทันทีที่วาง';

  @override
  String get pasteHidden =>
      'มีอักขระควบคุมที่มองไม่เห็น ทำเครื่องหมายไว้ด้านล่าง และจะถูกตัดออก';

  @override
  String get selectText => 'เลือกข้อความ';

  @override
  String get selectHow => 'ลากผ่านข้อความเพื่อเลือก';

  @override
  String get textSize => 'ขนาดตัวอักษร';

  @override
  String get smaller => 'เล็กลง';

  @override
  String get larger => 'ใหญ่ขึ้น';

  @override
  String get gestures => 'ท่าทางสัมผัส';

  @override
  String get gestureArrows => 'แตะค้างแล้วลาก: ปุ่มลูกศร';

  @override
  String get gestureTab => 'แตะสองครั้ง: Tab';

  @override
  String get gestureHold => 'แตะค้างแล้วปล่อย: เลือก คัดลอก วาง';

  @override
  String get gesturePinch => 'จีบนิ้ว: ขนาดตัวอักษร';

  @override
  String get keyLeft => 'ลูกศรซ้าย';

  @override
  String get keyRight => 'ลูกศรขวา';

  @override
  String get keyUp => 'ลูกศรขึ้น';

  @override
  String get keyDown => 'ลูกศรลง';

  @override
  String get keyLocked => 'ล็อกไว้';

  @override
  String get sshNotAllowed =>
      'อุปกรณ์อีกเครื่องไม่อนุญาต เจ้าของเครื่องเปิดสิทธิ์ให้อุปกรณ์นี้ได้';

  @override
  String get sshProxyRefused =>
      'พร็อกซีเข้าถึงเซิร์ฟเวอร์ไม่ได้ ตรวจพร็อกซีและที่อยู่';

  @override
  String get sshWrongSettings =>
      'ค่าที่ตั้งไว้ใช้ด้วยกันไม่ได้ แก้ไขโฮสต์แล้วตรวจอีกครั้ง';

  @override
  String get discardTitle => 'ทิ้งสิ่งที่แก้ไขไว้?';

  @override
  String get discard => 'ทิ้ง';

  @override
  String get keepEditing => 'แก้ไขต่อ';

  @override
  String get viewScreen => 'ดูหน้าจอ';

  @override
  String viewScreenOf(String name) {
    return 'ดูหน้าจอของ $name';
  }

  @override
  String screenOf(String name) {
    return 'หน้าจอของ $name';
  }

  @override
  String screenOpening(String name) {
    return 'กำลังเปิดหน้าจอของ $name…';
  }

  @override
  String screenLost(String name) {
    return 'การเชื่อมต่อกับ $name หลุด';
  }

  @override
  String get screenRelinking =>
      'จะเชื่อมต่อใหม่เองทันทีที่สองเครื่องติดต่อกันได้';

  @override
  String screenNotAllowed(String name) {
    return '$name ยังไม่อนุญาตให้เครื่องนี้ดูหน้าจอ';
  }

  @override
  String screenAllowHow(String name, String setting) {
    return 'ถ้าต้องการดูหน้าจอจากเครื่องนี้ ให้เปิด Zero Link บน $name เลือกเครื่องนี้ แล้วเปิด “$setting”';
  }

  @override
  String screenBusy(String name) {
    return 'มีอีกเครื่องกำลังดู $name อยู่';
  }

  @override
  String get screenBusyHow =>
      'ดูได้ครั้งละหนึ่งเครื่อง ปิดหน้าจอบนเครื่องนั้นก่อน แล้วลองอีกครั้ง';

  @override
  String screenUnsupported(String name) {
    return '$name ยังแสดงหน้าจอให้เครื่องอื่นดูไม่ได้';
  }

  @override
  String screenStopped(String name) {
    return '$name หยุดแสดงหน้าจอแล้ว';
  }

  @override
  String screenFailed(String name) {
    return 'แสดงหน้าจอของ $name ไม่ได้';
  }

  @override
  String inputBlocked(String name) {
    return 'ตอนนี้ $name ไม่รับการแตะและการพิมพ์สำหรับสิ่งที่อยู่ด้านหน้า มักเกิดกับหน้าจอล็อก และโปรแกรมที่เปิดด้วยสิทธิ์ผู้ดูแลระบบ';
  }

  @override
  String get viewOnly => 'ดูได้อย่างเดียว';

  @override
  String viewOnlyHow(String name, String setting) {
    return 'ถ้าต้องการใช้เมาส์และคีย์บอร์ดจากเครื่องนี้ ให้เปิด Zero Link บน $name เลือกเครื่องนี้ แล้วเปิด “$setting”';
  }

  @override
  String get keyboard => 'คีย์บอร์ด';

  @override
  String get useTouch => 'แตะสิ่งที่ต้องการโดยตรง';

  @override
  String get useTouchpad => 'ใช้เป็นทัชแพด';

  @override
  String get chooseDisplay => 'เลือกจอ';

  @override
  String get showSpeed => 'แสดงความเร็ว';

  @override
  String statsLine(
    String fps,
    String megabits,
    String network,
    String decoding,
  ) {
    return '$fps ภาพ/วินาที · $megabits Mbit/s · เครือข่าย $network ms · ถอดรหัส $decoding ms';
  }

  @override
  String get screenGesturesTouchpad =>
      'เลื่อนนิ้ว: ขยับตัวชี้\nแตะ: คลิก\nแตะสองนิ้ว: คลิกขวา\nกดค้างแล้วเลื่อน: ลาก\nเลื่อนสองนิ้ว: เลื่อนหน้า\nบีบหรือกางนิ้ว: ซูม';

  @override
  String get screenGesturesTouch =>
      'แตะ: คลิกตรงนั้น\nแตะสองนิ้ว: คลิกขวา\nกดค้างแล้วเลื่อน: ลาก\nเลื่อนนิ้ว: เลื่อนภาพที่ซูมอยู่\nเลื่อนสองนิ้ว: เลื่อนหน้า\nบีบหรือกางนิ้ว: ซูม';

  @override
  String get screenGesturesView =>
      'บีบหรือกางนิ้ว: ซูม\nเลื่อนนิ้ว: เลื่อนภาพที่ซูมอยู่';

  @override
  String get screenGesturesKeys =>
      'แตะ Ctrl, Alt หรือ Shift หนึ่งครั้ง: กดไว้สำหรับปุ่มถัดไป\nแตะสองครั้ง: กดค้างไว้จนกว่าจะแตะอีกครั้ง\nแตะ Win สองครั้ง: เปิดเมนู Start';

  @override
  String closeTitle(String name) {
    return 'ปิด $name?';
  }

  @override
  String closeManyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ปิด $count เซสชัน?',
    );
    return '$_temp0';
  }

  @override
  String get closeBody => 'โปรแกรมที่ยังทำงานอยู่ในนั้นจะจบลง';

  @override
  String get unsteady => 'เซิร์ฟเวอร์เงียบไปพักหนึ่ง กำลังรอคำตอบ…';

  @override
  String get keeperNone => 'ไม่ใช้';

  @override
  String get keyThisDevice => 'กุญแจของเครื่องนี้';

  @override
  String get keepSession => 'เปิดไว้ก่อน';

  @override
  String get sshCannotListen => 'เครื่องนี้เปิดพอร์ตให้ไม่สำเร็จ';

  @override
  String get fileNotFound => 'ไม่มีไฟล์หรือโฟลเดอร์นี้แล้ว';

  @override
  String get fileDenied => 'คุณไม่มีสิทธิ์เปิดหรือแก้ไขรายการนี้';

  @override
  String get fileExists => 'มีชื่อนี้อยู่แล้ว';

  @override
  String get fileBadName => 'เครื่องนี้ใช้ชื่อนั้นไม่ได้';

  @override
  String get fileChanged =>
      'ไฟล์เปลี่ยนไประหว่างคัดลอก ลองอีกครั้งเพื่อคัดลอกใหม่ตั้งแต่ต้น';

  @override
  String get filesOther => 'อีกฝั่งทำรายการนี้ไม่สำเร็จ ดิสก์อาจเต็ม';

  @override
  String get filesHere => 'เครื่องนี้อ่านหรือเขียนไฟล์ไม่สำเร็จ ดิสก์อาจเต็ม';

  @override
  String get upload => 'อัปโหลด';

  @override
  String get download => 'ดาวน์โหลด';

  @override
  String get transfers => 'การถ่ายโอน';

  @override
  String get transfersDone => 'ถ่ายโอนครบแล้ว';

  @override
  String get transfersAsk => 'มีรายการถ่ายโอนที่รอคุณ';

  @override
  String transfersLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'เหลืออีก $count รายการ',
    );
    return '$_temp0';
  }

  @override
  String get filesWhere => 'เปิดไฟล์บน';

  @override
  String get linkedDevice => 'อุปกรณ์ที่ลิงก์ไว้';

  @override
  String get newFolder => 'โฟลเดอร์ใหม่';

  @override
  String get refresh => 'โหลดใหม่';

  @override
  String get folder => 'โฟลเดอร์';

  @override
  String get folderUp => 'โฟลเดอร์ชั้นบน';

  @override
  String get goToFolder => 'ไปที่โฟลเดอร์';

  @override
  String get clearSelection => 'ยกเลิกการเลือก';

  @override
  String selectedCount(int count) {
    return 'เลือกไว้ $count รายการ';
  }

  @override
  String get rename => 'เปลี่ยนชื่อ';

  @override
  String get folderEmpty => 'โฟลเดอร์นี้ว่าง';

  @override
  String get hideHidden => 'ไม่แสดงไฟล์ที่ซ่อน';

  @override
  String showHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'แสดงไฟล์ที่ซ่อน $count รายการ',
    );
    return '$_temp0';
  }

  @override
  String get fileLink => 'ลิงก์';

  @override
  String deleteCount(int count) {
    return 'ลบ $count รายการ?';
  }

  @override
  String deleteFiles(String name) {
    return 'จะถูกลบออกจาก $name และย้อนกลับไม่ได้';
  }

  @override
  String deleteFolders(String name) {
    return 'โฟลเดอร์จะถูกลบพร้อมทุกอย่างข้างใน บน $name และย้อนกลับไม่ได้';
  }

  @override
  String get nameInvalid => 'พิมพ์ชื่อโดยไม่มี /';

  @override
  String get ok => 'ตกลง';

  @override
  String get open => 'เปิด';

  @override
  String get show => 'ดู';

  @override
  String get replace => 'เขียนทับ';

  @override
  String get clearDone => 'ล้างรายการที่เสร็จ';

  @override
  String cancelCopy(String name) {
    return 'ยกเลิก $name';
  }

  @override
  String removeFromList(String name) {
    return 'เอา $name ออกจากรายการ';
  }

  @override
  String pauseCopy(String name) {
    return 'หยุด $name ชั่วคราว';
  }

  @override
  String resumeCopy(String name) {
    return 'ทำต่อ $name';
  }

  @override
  String bytesOf(String done, String total) {
    return '$done จาก $total';
  }

  @override
  String get copyWaiting => 'รอคิว';

  @override
  String get copyStarting => 'กำลังเริ่ม…';

  @override
  String copyPaused(String progress) {
    return 'หยุดชั่วคราวที่ $progress';
  }

  @override
  String get copyExists => 'มีไฟล์ชื่อนี้อยู่แล้ว จะเขียนทับไหม';

  @override
  String get copyLeftover => 'หยุดแล้ว แต่ลบส่วนที่ค้างอยู่ไม่สำเร็จ';

  @override
  String copyDone(String size) {
    return 'เสร็จแล้ว $size';
  }

  @override
  String copySkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'เสร็จแล้ว แต่ข้ามไป $count รายการ',
    );
    return '$_temp0';
  }

  @override
  String get skippedTitle => 'รายการที่ข้าม';

  @override
  String get skippedWhy =>
      'ลิงก์ ไฟล์พิเศษ และชื่อที่เครื่องนี้ใช้ไม่ได้จะไม่ถูกคัดลอก';

  @override
  String get openTerminal => 'เปิดเทอร์มินัล';

  @override
  String get openFiles => 'เปิดไฟล์';

  @override
  String get forwardingNoHost =>
      'เข้าถึงฐานข้อมูล เว็บ หรืออะไรก็ตามที่อยู่หลังเซิร์ฟเวอร์ เหมือนทำงานอยู่บนเครื่องนี้ เริ่มจากเพิ่มโฮสต์ก่อน';

  @override
  String get newForward => 'เพิ่มการส่งต่อพอร์ต';

  @override
  String get editForward => 'แก้ไขการส่งต่อพอร์ต';

  @override
  String get forwards => 'รายการส่งต่อพอร์ต';

  @override
  String forwardLocal(String to, String place) {
    return '$to บน $place';
  }

  @override
  String forwardDynamic(String place) {
    return 'พร็อกซีผ่าน $place';
  }

  @override
  String forwardRemote(String to, String place) {
    return '$to ที่เครื่องนี้ ให้ $place ใช้';
  }

  @override
  String get forwardGone => 'โฮสต์ที่ไม่มีแล้ว';

  @override
  String get forwardNotNow => 'โฮสต์หรืออุปกรณ์ของรายการนี้ยังใช้ไม่ได้ตอนนี้';

  @override
  String get off => 'ปิดอยู่';

  @override
  String forwardOpen(String address) {
    return 'เปิดที่ $address';
  }

  @override
  String forwardOpenThere(String place, String address) {
    return 'เปิดบน $place ที่ $address';
  }

  @override
  String get copyAddress => 'คัดลอกที่อยู่';

  @override
  String get forwardKind => 'ต้องการทำอะไร';

  @override
  String get forwardLocalKind => 'เข้าถึงสิ่งที่อยู่หลังเซิร์ฟเวอร์';

  @override
  String get forwardLocalHow =>
      'เปิดพอร์ตบนเครื่องนี้ที่นำไปยังที่อยู่หนึ่งฝั่งโน้น';

  @override
  String get forwardDynamicKind => 'ท่องเว็บผ่านเซิร์ฟเวอร์';

  @override
  String get forwardDynamicHow =>
      'เปิดพร็อกซี SOCKS5 บนเครื่องนี้ ตั้งค่าในเบราว์เซอร์แล้วหน้าเว็บจะโหลดผ่านฝั่งโน้น';

  @override
  String get forwardRemoteKind => 'ให้เซิร์ฟเวอร์เข้าถึงสิ่งที่อยู่ที่นี่';

  @override
  String get forwardRemoteHow =>
      'เปิดพอร์ตบนเซิร์ฟเวอร์ที่นำมายังที่อยู่หนึ่งฝั่งนี้ โปรแกรมบนเซิร์ฟเวอร์นั้นใช้ได้';

  @override
  String get forwardThrough => 'ผ่าน';

  @override
  String get forwardThroughMissing => 'เลือกโฮสต์';

  @override
  String get choose => 'เลือก…';

  @override
  String get forwardTo => 'นำไปยัง';

  @override
  String get forwardToThere => 'ตามที่เซิร์ฟเวอร์มองเห็น เช่น localhost:5432';

  @override
  String get forwardToHere => 'ตามที่เครื่องนี้มองเห็น เช่น localhost:3000';

  @override
  String get forwardToInvalid => 'พิมพ์ที่อยู่พร้อมพอร์ต เช่น localhost:5432';

  @override
  String get forwardDeviceOnly =>
      'อุปกรณ์ที่ลิงก์ไว้นำไปได้เฉพาะตัวเอง ใช้ localhost ตามด้วยพอร์ต';

  @override
  String get portHere => 'พอร์ตบนเครื่องนี้ (ไม่ใส่ก็ได้)';

  @override
  String get portHereHow =>
      'ถ้าพอร์ตนี้ไม่ว่าง ระบบจะเปิดพอร์ตอื่นและแสดงให้เห็น';

  @override
  String get portThere => 'พอร์ตบนเซิร์ฟเวอร์ (ไม่ใส่ก็ได้)';

  @override
  String get portThereHow => 'เว้นว่างไว้ แล้วเซิร์ฟเวอร์จะเลือกพอร์ตที่ว่าง';

  @override
  String get portInvalid => 'พิมพ์ตัวเลข 1 ถึง 65535';

  @override
  String get deleteForwardTitle => 'ลบการส่งต่อพอร์ตนี้?';

  @override
  String get deleteForwardBody => 'ถ้าเปิดอยู่จะหยุดทันที';
}
