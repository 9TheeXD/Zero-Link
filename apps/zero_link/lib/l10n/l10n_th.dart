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
  String get renameDevice => 'ตั้งชื่อเครื่องนี้';

  @override
  String get renameDeviceHow =>
      'เครื่องอื่นของคุณจะเห็นชื่อนี้ เว้นว่างไว้เพื่อใช้ชื่อจากระบบ';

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
  String pairLink(String name) {
    return 'จับคู่กับ $name ไหม';
  }

  @override
  String get pairLinkOnly => 'ทำต่อเฉพาะเมื่อคุณเพิ่งสแกนรหัสบนเครื่องนั้นเอง';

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
  String get noAnswerOutside =>
      'อีกเครื่องไม่ตอบผ่านอินเทอร์เน็ต เครื่องนั้นอาจปิดอยู่ หรือเน็ตบ้านเปลี่ยนที่อยู่ไปแล้ว ถ้าเปลี่ยน ต้องลิงก์ในบ้านใหม่หนึ่งครั้ง หรือใช้ VPN อย่าง Tailscale หรือ WireGuard';

  @override
  String get wayCable => 'สาย USB';

  @override
  String get wayNetwork => 'Wi-Fi / LAN';

  @override
  String get wayInternet => 'อินเทอร์เน็ต';

  @override
  String get cableGuide => 'คู่มือ รวมถึง iPad รุ่นใส่ซิมไม่ได้';

  @override
  String get cableHow =>
      'ต่อคอมกับมือถือหรือแท็บเล็ตด้วยสาย เร็วและนิ่งกว่า Wi-Fi\n\n1. เสียบสาย แล้วปลดล็อกมือถือ\n2. Android: ในการตั้งค่า หาคำว่า “USB” แล้วเปิดการแชร์อินเทอร์เน็ตผ่าน USB\niPhone และ iPad: เปิดฮอตสปอตส่วนบุคคล แล้วแตะ “เชื่อถือ” คอมเครื่องนี้ คอม Windows ต้องมีแอป Apple Devices หรือ iTunes\n3. เปิด Zero Link ทั้งสองเครื่อง แล้วเชื่อมต่อ ถ้าเชื่อมต่อผ่าน Wi-Fi อยู่ ให้ตัดการเชื่อมต่อก่อน\n\nระหว่างนั้นคอมอาจใช้เน็ตของมือถือด้วย ถ้าไม่อยากเสียค่าเน็ต ให้ Android ต่อ Wi-Fi ไว้หรือปิดเน็ตมือถือ';

  @override
  String get outsideTitle => 'ลิงก์จากนอกบ้าน';

  @override
  String get outsideHow =>
      'ให้อุปกรณ์ที่จับคู่ไว้แล้วลิงก์มาที่เครื่องนี้ผ่านอินเทอร์เน็ตได้ ตอนที่ Zero Link เปิดอยู่ แอปจะขอให้เราเตอร์เปิดพอร์ตหนึ่งพอร์ต และปิดคืนเมื่อเลิกใช้ เปิดแล้วให้ลิงก์กันในบ้านหนึ่งครั้ง อุปกรณ์นั้นจะได้รู้ทางกลับมา';

  @override
  String get outsideLooking => 'กำลังถามเราเตอร์…';

  @override
  String get outsideOpen =>
      'พร้อมแล้ว ถ้าเน็ตบ้านเปลี่ยนที่อยู่ ให้ลิงก์ในบ้านใหม่อีกครั้ง';

  @override
  String get outsideOnlyIpv6 =>
      'ลิงก์ได้เฉพาะจากที่ที่มี IPv6 และต้องเป็นเราเตอร์ที่ยอมให้เข้า ถ้าลิงก์ไม่ได้ ใช้ VPN อย่าง Tailscale หรือ WireGuard แทน';

  @override
  String get outsideShared =>
      'ลิงก์จากนอกบ้านตรง ๆ ไม่ได้ เพราะเน็ตนี้ไม่มีที่อยู่ของตัวเองบนอินเทอร์เน็ต (CGNAT หรือมีเราเตอร์ซ้อนกัน) ใช้ VPN อย่าง Tailscale หรือ WireGuard บนทั้งสองเครื่อง แล้วลิงก์ในบ้านหนึ่งครั้ง';

  @override
  String get outsideClosed =>
      'เราเตอร์ไม่เปิดพอร์ตให้ ลองเปิด UPnP ในหน้าตั้งค่าของเราเตอร์ หรือใช้ VPN อย่าง Tailscale หรือ WireGuard บนทั้งสองเครื่อง แล้วลิงก์ในบ้านหนึ่งครั้ง';

  @override
  String get outsideFirewall => 'Windows Firewall ยังกันอุปกรณ์จากนอกบ้านไว้';

  @override
  String get outsideFirewallLeft =>
      'Windows Firewall ยังเปิดให้อุปกรณ์จากนอกบ้านอยู่';

  @override
  String get outsideFirewallFix => 'แก้ใน Windows';

  @override
  String get checkOutsideWhat =>
      'ให้อุปกรณ์ที่จับคู่ไว้ลิงก์มาจากเครือข่ายอื่น';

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
  String get updateDeclined =>
      'ตัวติดตั้งยังไม่เริ่ม ต้องกดอนุญาตให้ Windows ติดตั้งก่อน';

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
  String get hosts => 'เซิร์ฟเวอร์';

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
  String get hostSearch => 'ค้นหาเซิร์ฟเวอร์ หรือพิมพ์ user@host';

  @override
  String get hostPressEnter => 'กด Enter เพื่อเชื่อมต่อ';

  @override
  String get newHost => 'เพิ่มเซิร์ฟเวอร์';

  @override
  String get groups => 'กลุ่ม';

  @override
  String hostCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count เซิร์ฟเวอร์',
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
      'ยังไม่มีเซิร์ฟเวอร์ บันทึกไว้สักเครื่อง ครั้งต่อไปแตะครั้งเดียวก็เปิดได้';

  @override
  String get filesEmpty =>
      'เปิดดูและคัดลอกไฟล์บนเซิร์ฟเวอร์หรืออุปกรณ์ที่ลิงก์ไว้';

  @override
  String get forwardingEmpty =>
      'เข้าถึงฐานข้อมูล เว็บ หรืออะไรก็ตามที่อยู่หลังเซิร์ฟเวอร์ เหมือนทำงานอยู่บนเครื่องนี้';

  @override
  String get snippetsEmpty =>
      'บันทึกคำสั่งที่ใช้บ่อย แล้วส่งเข้าเทอร์มินัลที่เปิดอยู่ได้ทันที';

  @override
  String get keychainEmpty =>
      'ยังไม่มีกุญแจ กุญแจและรหัสผ่านที่บันทึกไว้ที่นี่จะถูกเข้ารหัส และจะไม่แสดงให้เห็นอีก';

  @override
  String get language => 'ภาษา';

  @override
  String get checkDevice => 'ตรวจเครื่องนี้';

  @override
  String get checkDeviceHow =>
      'ดูว่าสิ่งที่แต่ละฟีเจอร์ต้องใช้จากระบบของเครื่องนี้พร้อมหรือยัง';

  @override
  String get checkNow => 'เริ่มตรวจ';

  @override
  String get checkLooking => 'กำลังตรวจ…';

  @override
  String get checkReady => 'พร้อม';

  @override
  String get checkMissing => 'ยังไม่พร้อม';

  @override
  String get checkUnknown => 'ระบบไม่บอก';

  @override
  String get checkPage => 'เปิดเว็บทางการ';

  @override
  String get checkSystemBrings =>
      'ต้องตรงกับระบบของเครื่อง จึงไม่ได้แถมมากับแอป บางระบบอาจใช้ชื่ออื่น ลงแล้วยังไม่พร้อมให้ออกจากระบบแล้วเข้าใหม่';

  @override
  String get checkOpen => 'เปิดการตั้งค่า';

  @override
  String get checkInstall => 'ติดตั้ง';

  @override
  String checkFailed(String error) {
    return 'ทำไม่สำเร็จ: $error';
  }

  @override
  String checkNeeds(String names) {
    return 'ต้องลงเพิ่ม: $names';
  }

  @override
  String get checkFirewall => 'ไฟร์วอลล์';

  @override
  String get checkFirewallWhat =>
      'ให้อุปกรณ์อื่นในเครือข่ายเดียวกันเชื่อมต่อมาที่พีซีเครื่องนี้ได้';

  @override
  String get checkExtraWhat =>
      'ไดรเวอร์ที่เพิ่มจอให้พีซีเครื่องนี้ ต้องใช้เฉพาะเมื่ออยากมีจอเสริม';

  @override
  String get checkScreen => 'แชร์หน้าจอเครื่องนี้';

  @override
  String get checkScreenWhat =>
      'ระบบแชร์หน้าจอของเดสก์ท็อป (portal) กับ PipeWire ใช้ส่งภาพหน้าจอนี้';

  @override
  String get checkScreenWayland =>
      'ใช้ได้เฉพาะเดสก์ท็อปแบบ Wayland แต่เครื่องนี้ใช้แบบอื่นอยู่';

  @override
  String get checkControl => 'ให้เครื่องอื่นควบคุม';

  @override
  String get checkInputWhat =>
      'สิทธิ์ใช้ uinput ซึ่งเป็นคีย์บอร์ดและเมาส์เสมือนของเครื่องที่คุณอนุญาต';

  @override
  String get checkServiceWhat =>
      'บริการการช่วยเหลือพิเศษของ Zero Link ใช้แตะและพิมพ์แทนเครื่องที่คุณอนุญาต';

  @override
  String get checkCodecs => 'ตัวเข้ารหัสวิดีโอ';

  @override
  String get checkCodecsWhat =>
      'ปลั๊กอิน H.264 ของ GStreamer ใช้ดูจอเครื่องอื่นและแชร์จอนี้';

  @override
  String get checkSecrets => 'พวงกุญแจ';

  @override
  String get checkSecretsWhat =>
      'โปรแกรมอย่าง GNOME Keyring หรือ KWallet ใช้เก็บรหัสผ่านและกุญแจ SSH ให้ปลอดภัย';

  @override
  String get checkNotices => 'การแจ้งเตือน';

  @override
  String get checkNoticesWhat =>
      'บอกว่ายังเชื่อมต่ออยู่เบื้องหลัง และมีไฟล์รอให้คุณตอบรับ';

  @override
  String get checkBattery => 'ทำงานเบื้องหลังได้ต่อเนื่อง';

  @override
  String get checkBatteryWhat =>
      'ไม่บังคับ ใช้กันไม่ให้ Android ปิดการเชื่อมต่อเมื่อพับแอปไว้นานๆ';

  @override
  String get checkBatteryHow =>
      'ในหน้าที่เปิดขึ้น แตะ “แบตเตอรี่” แล้วเลือก “ไม่จำกัด” ถ้ามือถือมีรายการเปิดแอปอัตโนมัติหรือแอปที่พักการทำงาน ให้อนุญาต Zero Link ที่นั่นด้วย แบบนี้ใช้แบตเพิ่มขึ้นเล็กน้อย';

  @override
  String get checkCamera => 'กล้อง';

  @override
  String get checkCameraWhat =>
      'ใช้สแกนโค้ดเพื่อจับคู่ และเป็นกล้องให้คอมที่คุณอนุญาต';

  @override
  String get checkSound => 'เสียงของเครื่องนี้';

  @override
  String get checkSoundWhat =>
      'ให้เครื่องที่ดูจอนี้ได้ยินเสียงด้วย Android เรียกสิทธิ์นี้ว่าไมโครโฟน แต่ไมค์จะเปิดเฉพาะตอนเป็นไมค์ให้คอมที่คุณอนุญาต';

  @override
  String get checkLocal => 'เครือข่ายภายใน';

  @override
  String get checkLocalWhat => 'ใช้ค้นหาและเชื่อมต่ออุปกรณ์อื่นของคุณ';

  @override
  String get appearance => 'ธีม';

  @override
  String get likeSystem => 'ตามระบบ';

  @override
  String get themeLight => 'สว่าง';

  @override
  String get themeDark => 'มืด';

  @override
  String get themeBlack => 'ดำสนิท';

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
      'เห็นทุกอย่างบนหน้าจอ รวมถึงข้อความและรหัสผ่านที่แสดงขึ้นมา และได้ยินเสียงที่เครื่องนี้เล่น';

  @override
  String get controlTitle => 'ควบคุมเครื่องนี้';

  @override
  String get controlWhat => 'ใช้เมาส์และพิมพ์ได้ เหมือนนั่งอยู่หน้าเครื่อง';

  @override
  String get viewWhatPhone =>
      'เห็นทุกอย่างบนหน้าจอ รวมถึงข้อความและรหัสผ่านที่แสดงขึ้นมา และได้ยินเสียงที่แอปเล่น (Android 10 ขึ้นไป) Android จะถามคุณเมื่อมีเครื่องเริ่มดู และถามได้เฉพาะตอนที่เปิด Zero Link อยู่บนเครื่องนี้ สิทธิ์บันทึกเสียงที่ขอเพิ่มใช้กับเสียงนี้เท่านั้น ไม่ได้เปิดไมโครโฟน';

  @override
  String get controlWhatPhone => 'แตะ ปัด และพิมพ์ได้ เหมือนถือเครื่องอยู่';

  @override
  String get controlSetupTitle => 'อีกขั้นเดียว: Android ต้องอนุญาตก่อน';

  @override
  String get controlSetupWhat =>
      'Android เรียกสิ่งนี้ว่าบริการการช่วยเหลือพิเศษ เป็นสิทธิ์ที่กว้าง แอปที่ได้สิทธิ์นี้อ่านหน้าจอ แตะ และพิมพ์ได้ทุกที่ Zero Link ใช้เฉพาะการแตะ ปัด และพิมพ์จากเครื่องที่คุณอนุญาตให้ควบคุมเครื่องนี้ และอ่านเฉพาะช่องข้อความที่กำลังพิมพ์ ถ้าไม่เปิด เครื่องอื่นยังดูหน้าจอได้ แต่ควบคุมไม่ได้\n\nในหน้าการตั้งค่า เลือก Zero Link (อาจอยู่ใต้ “แอปที่ดาวน์โหลด”) แล้วเปิด';

  @override
  String get controlSetupOpen => 'เปิดการตั้งค่าของ Android';

  @override
  String get controlRestricted =>
      'ถ้า Android ขึ้นว่า “การตั้งค่าที่จำกัด” เป็นเพราะแอปนี้ไม่ได้ติดตั้งจาก Play Store ให้เปิดข้อมูลแอป แตะ ⋮ ที่มุมจอ เลือก “อนุญาตการตั้งค่าที่จำกัด” แล้วกลับมาเปิด Zero Link อีกครั้ง';

  @override
  String get openAppInfo => 'เปิดข้อมูลแอป';

  @override
  String get stayConnected => 'เชื่อมต่อต่อไปเมื่อออกจากแอป';

  @override
  String get stayConnectedHow =>
      'ออกจากแอปหรือปิดหน้าจอแล้วยังเชื่อมต่ออยู่ โดยมีการแจ้งเตือนแบบไม่มีเสียงบอกไว้ ใช้แบตเตอรี่เพิ่มขึ้นบ้าง ถ้าปัดแอปทิ้ง การเชื่อมต่อจะจบลง';

  @override
  String get inTray => 'ทำงานต่อใน tray';

  @override
  String get inTrayHow =>
      'ปิดหน้าต่างแล้ว Zero Link ยังทำงานอยู่ข้างนาฬิกา การเชื่อมต่อจึงไม่หลุด ถ้าต้องการปิดแอปจริง ให้เลือก “ออก” จากเมนูของไอคอนตรงนั้น';

  @override
  String get quit => 'ออก';

  @override
  String get linksChannel => 'การเชื่อมต่อ';

  @override
  String linkedTo(String names) {
    return 'เชื่อมต่อกับ $names';
  }

  @override
  String get linkedToHow => 'ยังเชื่อมต่ออยู่แม้ออกจากแอป';

  @override
  String seenBy(String name) {
    return '$name กำลังดูหน้าจอนี้';
  }

  @override
  String controlledBy(String name) {
    return '$name กำลังดูหน้าจอนี้และควบคุมได้';
  }

  @override
  String lookingFor(String names) {
    return 'กำลังหา $names';
  }

  @override
  String get lookingForHow =>
      'การเชื่อมต่อหลุด Zero Link จะลองใหม่ต่อไปอีก 5 นาที';

  @override
  String get stopSharing => 'หยุดแชร์หน้าจอ';

  @override
  String get terminalTitle => 'เปิดเทอร์มินัล';

  @override
  String get terminalWhat =>
      'สั่งคำสั่งหรือเปิดโปรแกรมใดก็ได้ด้วยบัญชีของคุณ โดยไม่ถามก่อน';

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
  String get editHost => 'แก้ไขเซิร์ฟเวอร์';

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
      'ตั้งค่าที่นี่ครั้งเดียว ทุกเซิร์ฟเวอร์ในกลุ่มจะใช้ตาม เว้นแต่จะตั้งของตัวเอง';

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
  String get jump => 'เชื่อมผ่านเซิร์ฟเวอร์อื่น';

  @override
  String get jumpHow => 'สำหรับเซิร์ฟเวอร์ที่ต้องเข้าผ่านเครื่องอื่นก่อน';

  @override
  String get jumpNext => 'แล้วผ่านเซิร์ฟเวอร์ต่อไป';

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
      'เซิร์ฟเวอร์ในกลุ่มจะยังอยู่และย้ายขึ้นไปหนึ่งชั้น แต่จะไม่ได้ใช้ค่าที่กลุ่มนี้ตั้งไว้อีก';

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
  String get sshWrong => 'เซิร์ฟเวอร์ไม่รับรหัสผ่านหรือคำตอบนั้น ลองอีกครั้ง';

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
  String get selectAllText => 'เลือกทั้งหมด';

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
      'ค่าที่ตั้งไว้ใช้ด้วยกันไม่ได้ แก้ไขเซิร์ฟเวอร์แล้วตรวจอีกครั้ง';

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
      'หนึ่งจอดูได้ครั้งละหนึ่งเครื่อง ปิดหน้าจอบนเครื่องนั้นก่อน หรือถ้าเป็นคอม ให้เพิ่มจอเสริมในหน้าตั้งค่าของคอมนั้น แล้วลองอีกครั้ง';

  @override
  String screenUnsupported(String name) {
    return '$name ยังแสดงหน้าจอให้เครื่องอื่นดูไม่ได้';
  }

  @override
  String screenNotInFront(String name) {
    return '$name ต้องถามเจ้าของเครื่องก่อน';
  }

  @override
  String screenNotInFrontHow(String name) {
    return 'ระบบของเครื่องนั้นถามได้เฉพาะตอนที่เปิด Zero Link อยู่ ให้เปิดแอปบน $name แล้วลองอีกครั้ง';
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
  String inputBlockedLinux(String name) {
    return '$name ไม่รับการแตะและการพิมพ์ เพราะ Zero Link บนเครื่องนั้นยังไม่มีสิทธิ์ควบคุมเมาส์และคีย์บอร์ด แพ็กเกจของ Arch จะให้สิทธิ์นี้หลังจากรีสตาร์ตเครื่องนั้น';
  }

  @override
  String inputBlockedAndroid(String name, String setting) {
    return '$name ให้ดูหน้าจอได้อย่างเดียว ถ้าต้องการควบคุม ให้เปิด Zero Link บนเครื่องนั้น เลือกเครื่องนี้ แล้วทำตามขั้นตอนใต้ “$setting”';
  }

  @override
  String androidBack(String name) {
    return 'ย้อนกลับบน $name';
  }

  @override
  String androidHome(String name) {
    return 'หน้าแรกของ $name';
  }

  @override
  String androidRecents(String name) {
    return 'แอปล่าสุดบน $name';
  }

  @override
  String inputBlocked(String setting, String name) {
    return 'ตอนนี้ $name ไม่รับการแตะและการพิมพ์สำหรับสิ่งที่อยู่ด้านหน้า มักเกิดกับหน้าจอล็อก และโปรแกรมที่เปิดด้วยสิทธิ์ผู้ดูแลระบบ เปิดให้ใช้ได้ที่ตั้งค่าของ Zero Link บนเครื่องนั้น หัวข้อ “$setting”';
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
  String get modeMouse => 'เมาส์';

  @override
  String get modeTouch => 'นิ้ว';

  @override
  String get modeController => 'จอย';

  @override
  String get modeLook => 'ดูอย่างเดียว';

  @override
  String modeNow(String mode) {
    return 'โหมด$mode';
  }

  @override
  String get fullScreen => 'เต็มหน้าจอ';

  @override
  String get leaveFullScreen => 'ออกจากเต็มหน้าจอ';

  @override
  String get sendSystemKeys => 'ส่ง Alt+Tab และปุ่ม Windows ไปด้วย';

  @override
  String get keepSystemKeys => 'ใช้ Alt+Tab และปุ่ม Windows กับเครื่องนี้';

  @override
  String get mouseAndKeys => 'เมาส์และคีย์บอร์ด';

  @override
  String get screenGesturesMouse =>
      'เมื่อตัวชี้อยู่บนภาพ เมาส์และล้อเลื่อนจะทำงานที่เครื่องนั้น\nคลิกที่ภาพแล้วคีย์บอร์ดจะพิมพ์ที่เครื่องนั้น\nบีบกางนิ้วบนทัชแพด หรือกด Ctrl+Alt+Shift พร้อมล้อเลื่อน, +, - หรือ 0: ซูมภาพ เฉพาะที่เครื่องนี้\nCtrl+Alt+Shift+Q: เอาคีย์บอร์ดกลับมา และออกจากเต็มหน้าจอ';

  @override
  String keysGoThere(String name) {
    return 'ปุ่มที่กดจะไปที่ $name กด Ctrl+Alt+Shift+Q เพื่อเอากลับมา';
  }

  @override
  String get turnSoundOff => 'ปิดเสียง';

  @override
  String get turnSoundOn => 'เปิดเสียง';

  @override
  String get chooseDisplay => 'เลือกจอ';

  @override
  String get showSpeed => 'แสดงความเร็ว';

  @override
  String statsWorst(String millis) {
    return 'ไปกลับช้าสุด $millis ms';
  }

  @override
  String statsSound(String percent) {
    return 'เสียงหาย $percent%';
  }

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
  String get screenGesturesAndroid =>
      'แตะ: แตะตรงนั้น\nแตะสองนิ้ว: ย้อนกลับ\nกดค้าง: กดค้างที่เครื่องนั้น\nกดค้างแล้วเลื่อน: ลาก\nเลื่อนสองนิ้ว: เลื่อนหน้า\nเลื่อนนิ้ว: เลื่อนภาพที่ซูมอยู่\nบีบหรือกางนิ้ว: ซูม';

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
  String folderEmptyIos(String folders) {
    return 'ไฟล์ที่เครื่องอื่นส่งมาจะเก็บไว้ที่นี่ พอมีไฟล์แล้วจะเห็นในแอป “ไฟล์” ด้วย ที่ “ใน iPad ของฉัน” (หรือ iPhone) แล้วเข้า Zero Link ถ้าจะเปิดโฟลเดอร์อื่น กดปุ่ม “$folders”';
  }

  @override
  String folderEmptyAndroid(String upload) {
    return 'Android ให้แอปเห็นเฉพาะไฟล์ที่แอปนี้บันทึกไว้เอง ถ้าจะส่งไฟล์อื่น กด “$upload” ข้างชื่อเซิร์ฟเวอร์แล้วเลือกไฟล์';
  }

  @override
  String get foldersOther => 'โฟลเดอร์อื่น';

  @override
  String get folderAdd => 'เปิดโฟลเดอร์อื่น…';

  @override
  String folderForget(String name) {
    return 'เอา “$name” ออกจากรายการนี้';
  }

  @override
  String get fileNotHere =>
      'ไฟล์นี้อยู่บนคลาวด์เท่านั้น และโหลดลงมาไม่ได้ ลองเช็กเน็ต หรือเปิดในแอป “ไฟล์” ก่อน';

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
      'เข้าถึงฐานข้อมูล เว็บ หรืออะไรก็ตามที่อยู่หลังเซิร์ฟเวอร์ เหมือนทำงานอยู่บนเครื่องนี้ เริ่มจากเพิ่มเซิร์ฟเวอร์ก่อน';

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
  String get forwardGone => 'เซิร์ฟเวอร์ที่ไม่มีแล้ว';

  @override
  String get forwardNotNow =>
      'เซิร์ฟเวอร์หรืออุปกรณ์ของรายการนี้ยังใช้ไม่ได้ตอนนี้';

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
  String get forwardThroughMissing => 'เลือกเซิร์ฟเวอร์';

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

  @override
  String get hideTransfers => 'ซ่อนรายการถ่ายโอน';

  @override
  String get copied => 'คัดลอกแล้ว';

  @override
  String get snippetsHow => 'เปิดใช้ในเทอร์มินัลได้จากปุ่มคำสั่งที่บันทึก';

  @override
  String get newSnippet => 'เพิ่มคำสั่ง';

  @override
  String get editSnippet => 'แก้ไขคำสั่ง';

  @override
  String snippetTo(String name) {
    return 'ส่งไปที่ $name';
  }

  @override
  String get snippetText => 'คำสั่ง';

  @override
  String get snippetMissing => 'พิมพ์คำสั่งก่อน';

  @override
  String get snippetRun => 'รันทันที';

  @override
  String get snippetRunHow => 'ถ้าปิด จะพิมพ์ไว้ให้ แล้วคุณกด Enter เอง';

  @override
  String get deleteSnippetBody => 'ย้อนกลับไม่ได้';

  @override
  String get keychainHow =>
      'กุญแจส่วนตัวถูกเข้ารหัสไว้บนเครื่องนี้และไม่แสดงให้เห็นอีก เซิร์ฟเวอร์ต้องการแค่กุญแจสาธารณะ';

  @override
  String get keys => 'กุญแจ';

  @override
  String get newKey => 'สร้างกุญแจ';

  @override
  String get newKeyHow => 'สร้างกุญแจแบบ Ed25519';

  @override
  String get importKey => 'นำเข้ากุญแจ';

  @override
  String get importKeyHow =>
      'เลือกไฟล์กุญแจส่วนตัว หรือวางข้อความของกุญแจ ไฟล์เดิมจะไม่ถูกแก้ไข';

  @override
  String get privateKey => 'กุญแจส่วนตัว';

  @override
  String get privateKeyPaste => 'ข้อความกุญแจส่วนตัว';

  @override
  String get keyMissing => 'เลือกไฟล์หรือวางกุญแจก่อน';

  @override
  String get passphrase => 'รหัสผ่านของกุญแจ';

  @override
  String get passphraseHow =>
      'ใส่เฉพาะเมื่อกุญแจมีรหัส ใช้ครั้งเดียวและไม่ถูกเก็บไว้';

  @override
  String get import => 'นำเข้า';

  @override
  String get create => 'สร้าง';

  @override
  String get chooseFile => 'เลือกไฟล์';

  @override
  String get chooseOtherFile => 'เลือกไฟล์อื่น';

  @override
  String get copyPublicKey => 'คัดลอกกุญแจสาธารณะ';

  @override
  String get publicKey => 'กุญแจสาธารณะ';

  @override
  String get publicKeyHow =>
      'ถ้าจะใช้ล็อกอิน ให้เพิ่มบรรทัดนี้ใน ~/.ssh/authorized_keys บนเซิร์ฟเวอร์';

  @override
  String get fingerprint => 'ลายนิ้วมือ';

  @override
  String get keyThisDeviceBroken => 'อ่านกุญแจของเครื่องนี้ไม่ได้';

  @override
  String keyUsedBy(String names) {
    return 'ใช้โดย $names';
  }

  @override
  String get deleteKeyBody =>
      'กู้กุญแจนี้คืนไม่ได้ และรายการที่ใช้อยู่จะไม่มีกุญแจที่เลือกไว้';

  @override
  String get knownHosts => 'เซิร์ฟเวอร์ที่เชื่อถือ';

  @override
  String get knownHostsHow =>
      'เซิร์ฟเวอร์ที่คุณเชื่อถือ จำด้วยลายนิ้วมือของกุญแจ';

  @override
  String get knownHostsEmpty =>
      'ยังไม่มีเซิร์ฟเวอร์ที่เชื่อถือ ระบบจะถามเมื่อเชื่อมต่อครั้งแรก';

  @override
  String get knownHostsOpen => 'ดูเซิร์ฟเวอร์ที่เชื่อถือ';

  @override
  String forgetHostTitle(String name) {
    return 'ลืม $name?';
  }

  @override
  String get forgetHostBody =>
      'ครั้งหน้าที่เชื่อมต่อ ระบบจะถามอีกครั้งว่าเชื่อถือกุญแจนี้หรือไม่';

  @override
  String get importHosts => 'นำเข้าจาก SSH';

  @override
  String get importHostsHow =>
      'เลือกไฟล์ตั้งค่า SSH ปกติคือ ~/.ssh/config คุณจะเห็นรายการก่อนบันทึก';

  @override
  String importNone(String path) {
    return 'ไม่มีเซิร์ฟเวอร์ใน $path';
  }

  @override
  String importFound(int count, String path) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'พบ $count เซิร์ฟเวอร์ใน $path',
    );
    return '$_temp0';
  }

  @override
  String importThrough(String names) {
    return 'ผ่าน $names';
  }

  @override
  String get importSaved => 'บันทึกไว้แล้ว';

  @override
  String get importNeeded => 'เซิร์ฟเวอร์อื่นต้องใช้';

  @override
  String importKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'คัดลอกกุญแจส่วนตัว $count ดอกด้วย',
    );
    return '$_temp0';
  }

  @override
  String get importKeysHow =>
      'จะถูกเข้ารหัสเก็บไว้ในหน้ากุญแจ ถ้าไม่คัดลอก เซิร์ฟเวอร์เหล่านี้จะไม่มีกุญแจที่เลือกไว้';

  @override
  String importLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ข้ามไป $count บรรทัด',
    );
    return '$_temp0';
  }

  @override
  String get leftOutMatch => 'ไม่รองรับกฎ Match สิ่งที่อยู่ใต้กฎนี้จะไม่มีผล';

  @override
  String get leftOutInclude =>
      'ไม่ได้อ่านไฟล์เหล่านี้ เลือกไฟล์เองที่นี่ถ้าต้องการนำเข้า';

  @override
  String get leftOutUnsupported => 'Zero Link ไม่มีการตั้งค่านี้';

  @override
  String importCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'นำเข้า $count เซิร์ฟเวอร์',
    );
    return '$_temp0';
  }

  @override
  String get importedWithout =>
      'นำเข้าเซิร์ฟเวอร์แล้ว แต่คัดลอกกุญแจเหล่านี้ไม่ได้ นำเข้าเองในหน้ากุญแจ แล้วเลือกให้เซิร์ฟเวอร์';

  @override
  String get terminal => 'เทอร์มินัล';

  @override
  String get terminalLook => 'หน้าตาเทอร์มินัล';

  @override
  String get resetTerminalLook => 'คืนหน้าตาเทอร์มินัลเป็นค่าเริ่มต้น';

  @override
  String lookOf(String name) {
    return 'หน้าตาของ $name';
  }

  @override
  String get hostLookHow =>
      'ใช้กับเซิร์ฟเวอร์นี้เท่านั้น ส่วนที่ไม่ได้ปรับจะเป็นไปตามหน้าตาของเทอร์มินัลทั้งหมด';

  @override
  String get reset => 'คืนค่าเริ่มต้น';

  @override
  String get resetLookTitle => 'คืนหน้าตาเป็นค่าเริ่มต้นไหม';

  @override
  String get resetLookBody =>
      'ธีม ฟอนต์ และส่วนอื่นจะกลับเป็นแบบแรกเริ่ม ธีมที่คุณสร้างไว้ยังอยู่';

  @override
  String get resetHostLookBody =>
      'เซิร์ฟเวอร์นี้จะกลับไปหน้าตาเหมือนเทอร์มินัลอื่น';

  @override
  String get colours => 'สี';

  @override
  String get font => 'ฟอนต์';

  @override
  String get moreLook => 'อื่นๆ';

  @override
  String get duplicateTheme => 'ทำสำเนาแล้วแก้ไข';

  @override
  String get editTheme => 'แก้ไขธีม';

  @override
  String get ownThemes => 'ของคุณและของแอป';

  @override
  String get darkThemes => 'มืด';

  @override
  String get lightThemes => 'สว่าง';

  @override
  String get themeLikeApp => 'ตามแอป';

  @override
  String copyOf(String name) {
    return '$name (สำเนา)';
  }

  @override
  String get deleteThemeBody => 'เทอร์มินัลที่ใช้ธีมนี้จะกลับไปใช้ธีมของแอป';

  @override
  String get hardToRead => 'ตัวหนังสืออ่านยากบนพื้นหลังนี้';

  @override
  String faintColours(String names) {
    return 'มองเห็นยากบนพื้นหลังนี้: $names';
  }

  @override
  String get colourBackground => 'พื้นหลัง';

  @override
  String get colourText => 'ตัวหนังสือ';

  @override
  String get colourCursor => 'เคอร์เซอร์';

  @override
  String get colourSelection => 'ส่วนที่เลือก';

  @override
  String get black => 'ดำ';

  @override
  String get red => 'แดง';

  @override
  String get green => 'เขียว';

  @override
  String get yellow => 'เหลือง';

  @override
  String get blue => 'น้ำเงิน';

  @override
  String get magenta => 'ม่วงแดง';

  @override
  String get cyan => 'ฟ้า';

  @override
  String get white => 'ขาว';

  @override
  String brightColour(String name) {
    return '$name (สว่าง)';
  }

  @override
  String get colourCode => 'รหัสสี';

  @override
  String get colourCodeWrong => 'ใช้เลขหรือตัวอักษร 0 ถึง f หกตัว';

  @override
  String get hue => 'เฉดสี';

  @override
  String get saturation => 'ความสด';

  @override
  String get lightness => 'ความสว่าง';

  @override
  String get openFont => 'ใช้ฟอนต์ของคุณเอง';

  @override
  String get openFontHow =>
      'ไฟล์ .ttf หรือ .otf ขนาดไม่เกิน 20 MB แอปจะเก็บสำเนาไว้';

  @override
  String get fontUnreadable => 'ไฟล์นี้ไม่ใช่ฟอนต์ที่แอปใช้ได้';

  @override
  String get fontUneven =>
      'ตัวอักษรของฟอนต์นี้กว้างไม่เท่ากัน ตัวหนังสือจึงอาจเรียงเป็นคอลัมน์ไม่สวย';

  @override
  String get lineHeight => 'ความสูงบรรทัด';

  @override
  String get letterSpacing => 'ระยะห่างตัวอักษร';

  @override
  String get cursorShape => 'รูปเคอร์เซอร์';

  @override
  String get cursorBlock => 'แท่งเต็ม';

  @override
  String get cursorUnderline => 'ขีดล่าง';

  @override
  String get cursorBar => 'ขีดตั้ง';

  @override
  String get cursorBlinks => 'เคอร์เซอร์กะพริบ';

  @override
  String get terminalPadding => 'ระยะขอบรอบตัวหนังสือ';

  @override
  String get bell => 'เมื่อโปรแกรมส่งเสียงเตือน';

  @override
  String get bellOff => 'ไม่ทำอะไร';

  @override
  String get bellFlash => 'กะพริบจอ';

  @override
  String get bellSound => 'เสียง';

  @override
  String get bellVibrate => 'สั่น';

  @override
  String get scrollback => 'จำนวนบรรทัดที่เลื่อนย้อนดูได้';

  @override
  String get scrollbackHow => 'ใช้กับเทอร์มินัลที่เปิดหลังจากนี้';

  @override
  String lineCount(String lines) {
    return '$lines บรรทัด';
  }

  @override
  String get editKeys => 'ปุ่มบนจอ';

  @override
  String get editKeysHow =>
      'แถบอยู่เหนือคีย์บอร์ดของเทอร์มินัล ปัดเพื่อเปลี่ยนแถบได้ ปุ่มทางขวาของแถบจะเปิดแผงปุ่มแทนที่คีย์บอร์ด โดยแต่ละหน้าเป็นหนึ่งกลุ่ม';

  @override
  String get addPage => 'เพิ่มหน้า';

  @override
  String get emptyPage => 'หน้าว่าง';

  @override
  String get newPage => 'หน้าใหม่';

  @override
  String get deletePage => 'ลบหน้านี้';

  @override
  String pageNumber(int count) {
    return 'หน้า $count';
  }

  @override
  String keyCount(int count) {
    return '$count ปุ่ม';
  }

  @override
  String get pageBar => 'แถบ';

  @override
  String get pageGrid => 'แผงปุ่ม';

  @override
  String get pageBasic => 'พื้นฐาน';

  @override
  String get pageSymbols => 'สัญลักษณ์';

  @override
  String get pageFunctionKeys => 'ปุ่ม F';

  @override
  String get resetKeysTitle => 'เอาหน้าปุ่มชุดแรกกลับมาไหม';

  @override
  String get resetKeysBody => 'หน้าที่คุณสร้างหรือแก้ไว้จะหายไป';

  @override
  String get keysPerRow => 'จำนวนปุ่มต่อแถว';

  @override
  String get keyHeight => 'ความสูงของปุ่ม';

  @override
  String get addKey => 'เพิ่มปุ่ม';

  @override
  String get editKey => 'แก้ไขปุ่ม';

  @override
  String removeNamed(String name) {
    return 'เอา $name ออก';
  }

  @override
  String moveNamed(String name) {
    return 'ย้าย $name';
  }

  @override
  String get keyDoes => 'ปุ่มนี้ทำอะไร';

  @override
  String get doKeys => 'กดปุ่ม';

  @override
  String get doText => 'พิมพ์ข้อความ';

  @override
  String get doRun => 'รันคำสั่ง';

  @override
  String get doSaved => 'ใช้คำสั่งที่บันทึก';

  @override
  String get doApp => 'สั่งงานแอป';

  @override
  String keyPresses(String keys) {
    return 'กด $keys';
  }

  @override
  String keyTypes(String text) {
    return 'พิมพ์ $text';
  }

  @override
  String keyRuns(String text) {
    return 'รัน $text';
  }

  @override
  String get keySaved => 'คำสั่งที่บันทึก';

  @override
  String get keyApp => 'สั่งงานแอป';

  @override
  String get keyHeld => 'กดค้างไว้ให้ปุ่มถัดไป';

  @override
  String get commandGone => 'คำสั่งที่ลบไปแล้ว';

  @override
  String get keyLabel => 'ป้ายบนปุ่ม (ไม่ใส่ก็ได้)';

  @override
  String get chooseKey => 'เลือกปุ่ม';

  @override
  String get chooseNextKey => 'แล้วกดปุ่มต่อ';

  @override
  String get chooseKeyHow =>
      'ถ้าต้องการกดพร้อม Ctrl, Alt หรือ Shift ให้เปิดก่อนแล้วค่อยเลือกปุ่ม';

  @override
  String get keySearch => 'ค้นหาปุ่ม หรือพิมพ์อักขระหนึ่งตัว';

  @override
  String get keyNotSecret =>
      'ส่วนนี้ไม่ได้เข้ารหัส ถ้ามีข้อมูลลับให้ใช้คำสั่งที่บันทึกแทน';

  @override
  String get keyboardShowHide => 'แสดงหรือซ่อนคีย์บอร์ด';

  @override
  String get nextPage => 'หน้าถัดไป';

  @override
  String get previousPage => 'หน้าก่อนหน้า';

  @override
  String fillIn(String command) {
    return 'เติม $command';
  }

  @override
  String get suggestCommands => 'แนะนำคำสั่ง';

  @override
  String get suggestCommandsHow =>
      'ระหว่างพิมพ์จะแสดงคำสั่งที่เคยรัน เก็บแบบเข้ารหัสไว้บนเครื่องนี้ รหัสผ่านที่พิมพ์ตอนโปรแกรมถามจะไม่ถูกอ่าน';

  @override
  String forgetCommand(String command) {
    return 'ลืม \"$command\" ไหม';
  }

  @override
  String get forgetCommandBody =>
      'จะไม่แนะนำคำสั่งนี้อีก ไม่ว่ากับเซิร์ฟเวอร์ไหน';

  @override
  String get forgetCommands => 'ลืมคำสั่งทั้งหมด';

  @override
  String get forgetCommandsTitle => 'ลืมคำสั่งที่เคยรันทั้งหมดไหม';

  @override
  String get forgetCommandsBody =>
      'คำแนะนำจะเริ่มใหม่ทั้งหมด คำสั่งที่บันทึกไว้ยังอยู่';

  @override
  String get commandsForgotten => 'ลืมคำสั่งทั้งหมดแล้ว';

  @override
  String get shortcuts => 'คีย์ลัด';

  @override
  String get shortcutsHow =>
      'แอปใช้ปุ่มเหล่านี้เอง ปุ่มอื่นส่งเข้าเทอร์มินัลทั้งหมด';

  @override
  String get resetShortcutsTitle => 'คืนคีย์ลัดทั้งหมดเป็นค่าเริ่มต้นไหม';

  @override
  String get resetShortcutsBody => 'คีย์ลัดที่คุณเปลี่ยนไว้จะหายไป';

  @override
  String get noShortcut => 'ไม่มี';

  @override
  String get removeShortcut => 'ไม่ใช้';

  @override
  String get pressShortcut =>
      'กดปุ่มที่ต้องการ โดยกด Ctrl หรือ Alt ค้างไว้ หรือใช้ปุ่ม F';

  @override
  String shortcutClash(String names) {
    return 'ใช้กับ $names อยู่ด้วย';
  }

  @override
  String get shortcutForPrograms => 'โปรแกรมในเทอร์มินัลจะไม่ได้รับปุ่มนี้';

  @override
  String get closeTab => 'ปิดเซสชัน';

  @override
  String get nextTab => 'แท็บถัดไป';

  @override
  String get previousTab => 'แท็บก่อนหน้า';

  @override
  String get largerText => 'ตัวหนังสือใหญ่ขึ้น';

  @override
  String get smallerText => 'ตัวหนังสือเล็กลง';

  @override
  String get acceptSuggestion => 'เติมคำสั่งที่แนะนำ';

  @override
  String get nextSuggestion => 'คำแนะนำถัดไป';

  @override
  String get pageControl => 'ปุ่ม Ctrl';

  @override
  String get pageBoth => 'ทั้งคู่';

  @override
  String get pageBothHow => 'อยู่เหนือคีย์บอร์ด และอยู่ในแผงปุ่มด้วย';

  @override
  String get showKeys => 'แสดงแผงปุ่ม';

  @override
  String get showKeyboard => 'แสดงคีย์บอร์ด';

  @override
  String get hideKeyboard => 'ซ่อน';

  @override
  String get panelKeys => 'ปุ่ม';

  @override
  String get panelCommands => 'คำสั่ง';

  @override
  String get editCommands => 'แก้ไขคำสั่งที่บันทึก';

  @override
  String get pageBarHow => 'อยู่เหนือคีย์บอร์ด';

  @override
  String get pageGridHow => 'เป็นกลุ่มหนึ่งในแผงที่แสดงแทนคีย์บอร์ด';

  @override
  String get sshNoUser =>
      'เซิร์ฟเวอร์นี้ต้องมีชื่อผู้ใช้ แก้ไขเซิร์ฟเวอร์ หรือพิมพ์แบบ ชื่อ@ที่อยู่';

  @override
  String get sshNoKeystore =>
      'เครื่องนี้ไม่มีที่เก็บความลับ จึงบันทึกเซิร์ฟเวอร์และคีย์ไม่ได้ ถ้าเป็น Linux ให้เปิด GNOME Keyring หรือ KWallet แล้วเปิด Zero Link ใหม่';

  @override
  String get sshVaultLocked =>
      'เปิดเซิร์ฟเวอร์ที่บันทึกไว้ไม่ได้ เพราะคีย์ที่เครื่องนี้เก็บไว้หายไปหรือไฟล์เสียหาย ไฟล์เดิมยังอยู่ครบไม่ถูกแก้ไข';

  @override
  String get variables => 'ตัวแปรสภาพแวดล้อม';

  @override
  String get variablesHow => 'บรรทัดละหนึ่งตัว เช่น LANG=en_US.UTF-8';

  @override
  String variablesInvalid(String line) {
    return '\"$line\" ไม่ใช่รูปแบบ NAME=value';
  }

  @override
  String forwardMoved(String address, String port) {
    return 'เปิดที่ $address เพราะพอร์ต $port ในเครื่องนี้ถูกใช้อยู่';
  }

  @override
  String get clipboardTitle => 'ส่งคลิปบอร์ดอัตโนมัติ';

  @override
  String get clipboardWhat =>
      'คัดลอกข้อความหรือรูปบนเครื่องหนึ่ง แล้ววางบนอีกเครื่องได้ทันที ต้องเปิดไว้ทั้งสองเครื่อง สิ่งที่โปรแกรมจัดการรหัสผ่านระบุว่าเป็นความลับจะไม่ถูกส่ง';

  @override
  String get mayClipboard => 'ส่งคลิปบอร์ดไปให้';

  @override
  String get mediaTitle => 'เพลงและเสียง';

  @override
  String get mediaWhat =>
      'ดูและคุมสิ่งที่กำลังเล่นบนเครื่องนี้ และปรับเสียงแยกแต่ละโปรแกรม';

  @override
  String get mayMedia => 'คุมเพลงและเสียง';

  @override
  String get systemTitle => 'ระบบ';

  @override
  String get systemWhat =>
      'ดูว่าเครื่องนี้ทำงานหนักแค่ไหนและโปรแกรมไหนอยู่หน้าสุด และสั่งล็อก พักเครื่อง รีสตาร์ต หรือปิดเครื่องได้';

  @override
  String get maySystem => 'ดูการทำงาน ล็อก และปิดเครื่อง';

  @override
  String get computerOpen => 'คุมเครื่องโดยไม่เปิดจอ';

  @override
  String computerGone(String name) {
    return '$name ไม่ได้เชื่อมต่ออยู่ หรือไม่อนุญาตเครื่องนี้แล้ว';
  }

  @override
  String computerFailed(String name) {
    return '$name ทำตามที่สั่งไม่ได้';
  }

  @override
  String commandSent(String name) {
    return 'ส่งคำสั่งไปที่ $name แล้ว';
  }

  @override
  String get nothingPlays => 'ตอนนี้ไม่มีอะไรเล่นอยู่';

  @override
  String get play => 'เล่น';

  @override
  String get pause => 'หยุดชั่วคราว';

  @override
  String get nextTrack => 'ถัดไป';

  @override
  String get previousTrack => 'ก่อนหน้า';

  @override
  String get playPosition => 'ตำแหน่งที่เล่น';

  @override
  String get volumeMain => 'เสียงหลัก';

  @override
  String get volumeSystem => 'เสียงของระบบ';

  @override
  String get volumeNone => 'เครื่องนี้ไม่มีลำโพง หรือไม่บอกระดับเสียง';

  @override
  String mute(String name) {
    return 'ปิดเสียง $name';
  }

  @override
  String unmute(String name) {
    return 'เปิดเสียง $name';
  }

  @override
  String get loadTitle => 'การทำงานของเครื่อง';

  @override
  String get loadCpu => 'ซีพียู';

  @override
  String get loadGpu => 'การ์ดจอ';

  @override
  String get loadMemory => 'แรม';

  @override
  String get loadHeat => 'อุณหภูมิ';

  @override
  String get loadBoard => 'เมนบอร์ด';

  @override
  String get loadNetwork => 'เน็ตเวิร์ก';

  @override
  String get loadDisk => 'ดิสก์';

  @override
  String get loadRead => 'อ่าน';

  @override
  String get loadWrite => 'เขียน';

  @override
  String get loadUnknown => 'ระบบของเครื่องนั้นไม่บอก';

  @override
  String get powerTitle => 'เปิดปิดเครื่อง';

  @override
  String get powerNone => 'เครื่องนี้ไม่ให้สั่งจากที่นี่โดยไม่มีรหัสผ่าน';

  @override
  String get powerLock => 'ล็อก';

  @override
  String get powerSleep => 'พักเครื่อง';

  @override
  String get powerRestart => 'รีสตาร์ต';

  @override
  String get powerOff => 'ปิดเครื่อง';

  @override
  String powerRestartAsk(String name) {
    return 'รีสตาร์ต $name ไหม';
  }

  @override
  String powerOffAsk(String name) {
    return 'ปิดเครื่อง $name ไหม';
  }

  @override
  String get powerAskHow => 'งานที่เปิดค้างไว้บนเครื่องนั้นควรบันทึกก่อน';

  @override
  String get wake => 'ปลุกเครื่อง';

  @override
  String get wakeHow =>
      'ใช้ได้เมื่อเปิด Wake-on-LAN ใน BIOS และในการ์ดแลนของเครื่องนั้นไว้แล้ว';

  @override
  String wakeSent(String name) {
    return 'ส่งแล้ว $name อาจใช้เวลาสักครู่กว่าจะขึ้นมา';
  }

  @override
  String get wakeFailed => 'ส่งไม่ได้ ตรวจว่าเครื่องนี้อยู่ในเครือข่ายเดียวกัน';

  @override
  String get noticesTitle => 'การแจ้งเตือน';

  @override
  String get noticesWhat =>
      'อ่านการแจ้งเตือนของเครื่องนี้ และตอบข้อความจากตรงนั้นได้';

  @override
  String get mayNotices => 'อ่านการแจ้งเตือน';

  @override
  String get cameraTitle => 'กล้องและไมค์';

  @override
  String get cameraWhat => 'เป็นกล้องและไมค์ให้เครื่องนี้ เหมือนเสียบต่ออยู่';

  @override
  String get mayCamera => 'เป็นกล้องและไมค์';

  @override
  String get sendClipboard => 'ส่งคลิปบอร์ด';

  @override
  String clipboardSent(String name) {
    return 'ส่งแล้ว วางบน $name ได้เลย';
  }

  @override
  String clipboardNotSent(String name) {
    return 'ส่งคลิปบอร์ดไปที่ $name ไม่ได้ ลองอีกครั้ง';
  }

  @override
  String get clipboardEmpty =>
      'ไม่มีข้อความหรือรูปในคลิปบอร์ด หรือระบบไม่ให้ Zero Link อ่าน';

  @override
  String get clipboardSecret =>
      'สิ่งนี้ถูกระบุว่าเป็นความลับ Zero Link จึงไม่ส่ง';

  @override
  String get clipboardTooLong =>
      'ใหญ่เกินไป Zero Link ส่งข้อความได้ไม่เกิน 1 MB และรูปไม่เกิน 32 MB';

  @override
  String get sendFiles => 'ส่งไฟล์';

  @override
  String sharingNeedsUpdate(String name) {
    return '$name ใช้ Zero Link รุ่นเก่า อัปเดตบนเครื่องนั้นก่อน จึงจะส่งไฟล์และแชร์คลิปบอร์ดได้';
  }

  @override
  String offerTitle(String name) {
    return '$name ต้องการส่งไฟล์ให้คุณ';
  }

  @override
  String offerSize(int count, String size) {
    return '$count ไฟล์ $size';
  }

  @override
  String andMore(int count) {
    return 'และอีก $count ไฟล์';
  }

  @override
  String filesAndMore(String name, int count) {
    return '$name และอีก $count ไฟล์';
  }

  @override
  String get offerDownloads =>
      'ไฟล์จะอยู่ในโฟลเดอร์ดาวน์โหลด โดยไม่ทับไฟล์เดิม';

  @override
  String get offerFilesApp =>
      'ไฟล์จะอยู่ในโฟลเดอร์ Zero Link ในแอปไฟล์ โดยไม่ทับไฟล์เดิม';

  @override
  String offerFolder(String folder) {
    return 'ไฟล์จะอยู่ใน $folder โดยไม่ทับไฟล์เดิม';
  }

  @override
  String get accept => 'รับไฟล์';

  @override
  String get refuse => 'ไม่รับ';

  @override
  String get receiving => 'กำลังรับ';

  @override
  String get sending => 'กำลังส่ง';

  @override
  String sharePaused(String done) {
    return '$done การเชื่อมต่อหลุด จะส่งต่อเมื่อเชื่อมต่อกันอีกครั้งและเปิด Zero Link อยู่ทั้งสองเครื่อง';
  }

  @override
  String shareAsked(String name) {
    return 'รอ $name ตอบรับ ถ้าเครื่องนั้นไม่ถาม ให้เปิด Zero Link บนเครื่องนั้น';
  }

  @override
  String shareSent(String name) {
    return 'ส่งให้ $name แล้ว';
  }

  @override
  String shareReceived(String name) {
    return 'ได้รับจาก $name แล้ว';
  }

  @override
  String shareRefused(String name) {
    return '$name ไม่รับไฟล์';
  }

  @override
  String shareCancelled(String name) {
    return '$name ยกเลิกแล้ว';
  }

  @override
  String shareNoSpace(String name) {
    return 'พื้นที่บน $name ไม่พอ';
  }

  @override
  String get shareNoSpaceHere => 'พื้นที่บนเครื่องนี้ไม่พอ';

  @override
  String shareNotSaved(String name) {
    return '$name บันทึกไฟล์ไม่ได้';
  }

  @override
  String get shareNotSavedHere => 'บันทึกไฟล์บนเครื่องนี้ไม่ได้';

  @override
  String get shareUnreadable => 'มีไฟล์ที่อ่านไม่ได้ หรือถูกแก้ไขระหว่างส่ง';

  @override
  String shareUnavailable(String name) {
    return '$name ยังรับไฟล์ไม่ได้ เปิด Zero Link บนเครื่องนั้น ตอบคำถามที่ค้างอยู่ แล้วลองใหม่';
  }

  @override
  String tooManyFiles(int count) {
    return 'ไฟล์มากเกินไป เลือกได้ครั้งละไม่เกิน $count ไฟล์';
  }

  @override
  String get offersChannel => 'ไฟล์ที่รอรับ';

  @override
  String offerNotice(String files) {
    return '$files เปิด Zero Link เพื่อรับหรือไม่รับ';
  }

  @override
  String get shareTo => 'ส่งไปที่';

  @override
  String get shareNobody =>
      'ยังไม่มีเครื่องที่เชื่อมต่อและรับไฟล์ได้ เปิด Zero Link บนอีกเครื่อง';

  @override
  String get sharePreparing => 'กำลังเตรียมไฟล์…';

  @override
  String get shareFailed =>
      'แอปนั้นไม่ได้ส่งไฟล์มาให้ หรือพื้นที่บนเครื่องนี้ไม่พอ';

  @override
  String shareOnlyFiles(String button) {
    return 'Zero Link รับได้เฉพาะไฟล์จากแอปอื่น ถ้าต้องการส่งข้อความ ให้คัดลอกแล้วใช้ “$button”';
  }

  @override
  String get fileOtherDrive =>
      'อยู่คนละไดรฟ์ จึงยังไม่ได้ย้ายอะไร ให้คัดลอกไปแทน';

  @override
  String get fileImage => 'รูปภาพ';

  @override
  String get fileVideo => 'วิดีโอ';

  @override
  String get fileAudio => 'เสียง';

  @override
  String get fileDocument => 'เอกสาร';

  @override
  String get fileCode => 'โค้ด';

  @override
  String get fileText => 'ข้อความ';

  @override
  String get fileArchive => 'ไฟล์บีบอัด';

  @override
  String get fileProgram => 'โปรแกรม';

  @override
  String get fileOther => 'ไฟล์';

  @override
  String get filesView => 'มุมมองและการเรียง';

  @override
  String get filesList => 'รายการ';

  @override
  String get filesGrid => 'ตาราง';

  @override
  String get filesItemSize => 'ขนาดที่แสดง';

  @override
  String get filesSortBy => 'เรียงตาม';

  @override
  String get filesSize => 'ขนาด';

  @override
  String get filesDate => 'วันที่';

  @override
  String get filesType => 'ชนิด';

  @override
  String get filesUp => 'น้อยไปมาก';

  @override
  String get filesDown => 'มากไปน้อย';

  @override
  String get filesMore => 'คำสั่งอื่น';

  @override
  String get filesMove => 'ย้าย';

  @override
  String filesMoveHere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'กำลังย้าย $count รายการ เปิดโฟลเดอร์ปลายทาง',
    );
    return '$_temp0';
  }

  @override
  String filesCopyHere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count รายการที่จะคัดลอกมาที่นี่',
    );
    return '$_temp0';
  }

  @override
  String get filePreview => 'ดูตัวอย่าง';

  @override
  String get fileNext => 'ไฟล์ถัดไป';

  @override
  String get filePrevious => 'ไฟล์ก่อนหน้า';

  @override
  String get previewNone => 'ไฟล์ชนิดนี้ดูตัวอย่างไม่ได้';

  @override
  String get previewTooBig => 'ไฟล์นี้ใหญ่เกินกว่าจะดูตัวอย่างได้';

  @override
  String previewAsk(String size) {
    return 'ต้องโหลด $size ก่อนจึงจะดูได้';
  }

  @override
  String get previewLoading => 'กำลังโหลด…';

  @override
  String get previewLoad => 'โหลด';

  @override
  String previewCut(String size) {
    return 'แสดงเฉพาะ $size แรก';
  }

  @override
  String get previewBroken => 'แสดงรูปนี้ไม่ได้';

  @override
  String get screenGesturesEvery =>
      'ทุกนิ้วที่แตะที่นี่จะแตะที่เครื่องนั้นเหมือนกัน พร้อมกันได้สิบนิ้ว\nถ้าจะซูมภาพที่นี่ ให้เปิด \"เพิ่มเติม\" ในแถบเครื่องมือ แล้วลากแถบเลื่อนเพื่อเลื่อนภาพ';

  @override
  String get screenGesturesPen =>
      'ปากกาจะวาดที่เครื่องนั้นได้ พร้อมน้ำหนักมือ ความเอียง และยางลบ';

  @override
  String get captureMouse => 'จับเมาส์ไว้สำหรับเล่นเกม';

  @override
  String mouseCaptured(String name) {
    return 'ตอนนี้เมาส์ใช้ได้เฉพาะที่ $name กด Ctrl+Alt+Shift+Q เพื่อเอากลับมา';
  }

  @override
  String get captureFailed =>
      'เดสก์ท็อปของเครื่องนี้ไม่ให้แอปจับเมาส์ ถ้าเป็น Linux ต้องใช้เดสก์ท็อปแบบ Wayland';

  @override
  String get inputOptions => 'ตัวชี้ ซูม และจอยเกม';

  @override
  String get zoomIn => 'ซูมเข้า';

  @override
  String get zoomOut => 'ซูมออก';

  @override
  String get wholeScreen => 'ดูทั้งจอ';

  @override
  String get follow => 'ตอนซูมอยู่ ให้ภาพเลื่อนตามตัวชี้';

  @override
  String get followEdge => 'เมื่อตัวชี้ไปถึงขอบภาพ';

  @override
  String get followCentre => 'ตลอดเวลา ให้ตัวชี้อยู่ตรงกลาง';

  @override
  String get followOff => 'ไม่ตาม เลื่อนเองหรือใช้แถบเลื่อน';

  @override
  String get screenGesturesViewMouse =>
      'Ctrl+ล้อเลื่อน หรือบีบกางนิ้วบนทัชแพด: ซูมภาพ เฉพาะที่เครื่องนี้\nล้อเลื่อน หรือเลื่อนสองนิ้วบนทัชแพด: เลื่อนภาพที่ซูมอยู่';

  @override
  String get pointerSpeed => 'ความเร็วตัวชี้';

  @override
  String get pointerAcceleration => 'ยิ่งขยับเร็ว ตัวชี้ยิ่งไปไกล';

  @override
  String get pointerCurve =>
      'แนวนอนคือความเร็วมือ แนวตั้งคือความเร็วตัวชี้ ใช้กับโหมดทัชแพดและตอนจับเมาส์';

  @override
  String get controllerSize => 'ขนาดจอยบนหน้าจอ';

  @override
  String get controllerHow =>
      'จอยเกมที่ต่อกับเครื่องนี้ใช้ที่เครื่องนั้นได้ด้วย';

  @override
  String get controllerHowPhone =>
      'จอยเกมที่ต่อกับเครื่องนี้และจอยบนหน้าจอนี้ใช้ที่เครื่องนั้นได้\nแตะก้านจอยแล้วแตะค้าง: กดก้านจอยลง';

  @override
  String get leftStick => 'ก้านจอยซ้าย';

  @override
  String get rightStick => 'ก้านจอยขวา';

  @override
  String get padUp => 'ขึ้น';

  @override
  String get padDown => 'ลง';

  @override
  String get padLeft => 'ซ้าย';

  @override
  String get padLayout => 'แบบจอย';

  @override
  String get padRetro => 'ย้อนยุค';

  @override
  String get padEdit => 'จัดปุ่มจอย';

  @override
  String get padEditHow =>
      'ลากปุ่มเพื่อย้าย หรือแตะปุ่มเพื่อปรับขนาด แนวนอนกับแนวตั้งจัดแยกกัน';

  @override
  String get padHide => 'ซ่อนปุ่มนี้';

  @override
  String get padAdd => 'เพิ่มปุ่ม';

  @override
  String get padCopy => 'ทำสำเนาเป็นแบบใหม่';

  @override
  String get padMovePanel => 'ย้ายแผงนี้ขึ้นหรือลง';

  @override
  String get padFold => 'ย่อแผงนี้';

  @override
  String get padUnfold => 'ขยายแผงนี้';

  @override
  String get controllerOpacity => 'ความชัดของจอยบนหน้าจอ';

  @override
  String get padCross => 'ปุ่มทิศทาง';

  @override
  String get padButtons => 'ปุ่มสี่ปุ่มทางขวา';

  @override
  String get padRight => 'ขวา';

  @override
  String get gyro => 'หมุนเครื่องนี้เพื่อบังคับ ขณะใช้จอยเกม';

  @override
  String get gyroStick => 'ก้านจอยขวา';

  @override
  String get gyroMouse => 'เมาส์';

  @override
  String get gyroSpeed => 'หมุนแล้วขยับมากแค่ไหน';

  @override
  String get gyroMissing => 'เครื่องนี้ไม่มีเซนเซอร์ที่บอกว่ากำลังหมุน';

  @override
  String controllerMissing(String name) {
    return '$name ต้องมีไดรเวอร์สำหรับจอยเกมก่อน';
  }

  @override
  String controllerNeeds(String name) {
    return 'Zero Link เป็นจอยเกมให้ $name ได้ แต่ Windows ต้องมีไดรเวอร์ ViGEmBus ก่อน ติดตั้งที่ $name แล้วเปิดจอยที่นี่อีกครั้ง';
  }

  @override
  String get controllerDriverWhy =>
      'ผู้พัฒนาเลิกดูแลไดรเวอร์นี้แล้ว แต่ยังใช้งานได้ Zero Link จึงไม่ได้ใส่มาให้ และให้คุณเลือกติดตั้งเอง';

  @override
  String get controllerCheck => 'จอยเกม';

  @override
  String get controllerDriverWhat =>
      'ให้จอยเกมของเครื่องที่เชื่อมต่อใช้กับเกมบนคอมเครื่องนี้ได้';

  @override
  String get viewOptions => 'ภาพ เสียง และขนาดจอ';

  @override
  String get hideToolbar => 'ซ่อนแถบเครื่องมือ';

  @override
  String get showToolbar => 'แสดงแถบเครื่องมือ';

  @override
  String get toolbarAutomatic => 'วางแถบเครื่องมือตรงที่ว่าง';

  @override
  String get toolbarLeft => 'แถบเครื่องมือด้านซ้าย';

  @override
  String get toolbarTop => 'แถบเครื่องมือด้านบน';

  @override
  String get toolbarRight => 'แถบเครื่องมือด้านขวา';

  @override
  String get toolbarBottom => 'แถบเครื่องมือด้านล่าง';

  @override
  String get receiveTitle => 'ภาพและเสียงที่รับ';

  @override
  String get receiveHow =>
      'ยิ่งมากยิ่งคมชัด แต่เครือข่ายต้องเร็วพอ ถ้าภาพไม่ขึ้นบนเครื่องนี้ ให้เลือกขนาดเล็กลง';

  @override
  String get pictureSize => 'ความละเอียดภาพ';

  @override
  String get pictureRate => 'ความลื่นไหล';

  @override
  String get pictureQuality => 'คุณภาพภาพ';

  @override
  String get soundQuality => 'คุณภาพเสียง';

  @override
  String upToPixels(String pixels) {
    return 'ไม่เกิน $pixels พิกเซล';
  }

  @override
  String hertz(String number) {
    return '$number Hz';
  }

  @override
  String get qualityLow => 'ต่ำ';

  @override
  String get qualityMedium => 'กลาง';

  @override
  String get qualityHigh => 'สูง';

  @override
  String get qualityHighest => 'สูงสุด';

  @override
  String displayOf(String name) {
    return 'จอของ $name';
  }

  @override
  String get fitDisplay => 'ปรับให้พอดีกับเครื่องนี้';

  @override
  String get displaySize => 'ขนาดจอ';

  @override
  String get displayRate => 'อัตรารีเฟรช';

  @override
  String get displayComesBack => 'เลิกดูแล้วจะกลับเป็นเหมือนเดิม';

  @override
  String get displayStays =>
      'จอนี้เป็นจอเสริม ขนาดจะคงอยู่แบบนี้จนกว่าจะมีคนเปลี่ยน';

  @override
  String get extraDisplay => 'จอเสริม';

  @override
  String get extraDisplayHow =>
      'เพิ่มจอให้คอมเครื่องนี้ แล้วเปิดดูจากอุปกรณ์ที่เชื่อมต่อ เหมือนต่อจอเพิ่ม จะใช้กี่เครื่องก็เพิ่มเครื่องละจอ';

  @override
  String get extraDisplayFirst =>
      'Windows จะขอสิทธิ์ผู้ดูแลทุกครั้งที่เพิ่มหรือลบจอ ครั้งแรกจะถามด้วยว่าเชื่อถือไดรเวอร์จาก SignPath Foundation หรือไม่';

  @override
  String get extraNotAdded =>
      'ยังไม่ได้ติดตั้งไดรเวอร์ ต้องกดอนุญาตในคำถามของ Windows ทั้งสองครั้ง';

  @override
  String get extraNoMore =>
      'ไม่มีจอให้เพิ่มแล้ว ถ้า Windows ถามให้กดอนุญาต มีได้สูงสุด 16 จอ';

  @override
  String get addOneDisplay => 'เพิ่มจอ';

  @override
  String get removeThisDisplay => 'ลบจอนี้';

  @override
  String get extraPlace =>
      'จอจะอยู่จนกว่าจะลบที่นี่ ขนาดและตำแหน่งคงเดิม ไม่ว่าเครื่องไหนจะเปิดดู ย้ายตำแหน่งได้ในการตั้งค่าจอของคอมเครื่องนี้';

  @override
  String extraSpare(int count) {
    return 'มีจออีก $count จอที่สร้างไว้แต่ไม่ได้ใช้ ซึ่งอาจทำให้คอมช้า';
  }

  @override
  String get extraRemoveSpare => 'เอาออก';

  @override
  String get extraUnsupported =>
      'เดสก์ท็อปนี้เพิ่มจอไม่ได้ ใช้ได้บน KDE Plasma 6, GNOME, Sway และ Hyprland';

  @override
  String get extraLacksSizes =>
      'ไดรเวอร์ในคอมเครื่องนี้มีแต่สัดส่วนของจอคอม เช่น 16:9';

  @override
  String get extraAddSizes => 'เพิ่มขนาดของแท็บเล็ต';

  @override
  String displayNotChanged(String error) {
    return 'เปลี่ยนจอไม่สำเร็จ: $error';
  }

  @override
  String get checkIphone => 'ควบคุม iPhone หรือ iPad';

  @override
  String get checkIphoneWhat =>
      'บลูทูธ ใช้ให้คอมเครื่องนี้ทำหน้าที่เป็นเมาส์และคีย์บอร์ดของเครื่องนั้น';

  @override
  String get checkExtensionWhat => 'ส่วนของแอปที่ iOS ส่งภาพหน้าจอมาให้';

  @override
  String get checkHevc => 'วิดีโอ HEVC';

  @override
  String get checkHevcWhat =>
      'ดูจอเครื่องอื่นโดยใช้เน็ตน้อยลง ถ้าไม่มีก็ใช้ H.264 แทน ทุกอย่างยังใช้ได้';

  @override
  String get checkHevcWhy =>
      'Microsoft ขายอยู่ในสโตร์ จึงแถมมากับแอปไม่ได้ และการ์ดจอต้องรองรับ HEVC ด้วย';

  @override
  String get checkDeckWhat => 'ให้เครื่องอื่นเปิดไฟล์และเว็บบนเครื่องนี้';

  @override
  String get deckOpen => 'Macro Deck (แผงปุ่มลัด)';

  @override
  String deckOf(String name) {
    return 'ปุ่มลัดของ $name';
  }

  @override
  String get deckEdit => 'แก้ไขปุ่ม';

  @override
  String get deckStop => 'หยุดที่ทำอยู่';

  @override
  String get deckMore => 'เพิ่มเติม';

  @override
  String get deckGrid => 'ขนาดตาราง';

  @override
  String get deckColumns => 'จำนวนปุ่มแนวนอน';

  @override
  String get deckRows => 'จำนวนแถวต่อหน้าจอ';

  @override
  String get deckExport => 'บันทึกเป็นไฟล์';

  @override
  String deckExportTo(String name) {
    return 'ส่งเป็นไฟล์ไปที่ $name';
  }

  @override
  String get deckExported => 'บันทึกแล้ว';

  @override
  String get deckExportFailed => 'เขียนไฟล์ไม่สำเร็จ';

  @override
  String get deckImport => 'เพิ่มจากไฟล์';

  @override
  String get deckImportHow =>
      'เลือกไฟล์ที่ Zero Link บันทึกไว้ จะเห็นก่อนว่าแต่ละปุ่มทำอะไร แล้วค่อยตัดสินใจเก็บ';

  @override
  String get deckImportRisky =>
      'ปุ่มในไฟล์นี้กดคีย์บอร์ด พิมพ์ หรือเปิดโปรแกรมได้ ซึ่งทำอะไรกับคอมก็ได้ เก็บไว้เฉพาะเมื่อเชื่อใจที่มา';

  @override
  String deckImportAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'เพิ่ม $count หน้านี้',
    );
    return '$_temp0';
  }

  @override
  String get deckImportEmpty => 'ไม่มีปุ่ม';

  @override
  String get deckNotOne => 'ไฟล์นี้ไม่ใช่แผงปุ่มของ Zero Link หรือไฟล์เสีย';

  @override
  String get deckTooBig => 'มีขนาดใหญ่เกินกว่าที่แผงปุ่มรับได้';

  @override
  String deckUnknownAct(String what) {
    return 'เวอร์ชันนี้ไม่รู้จักคำสั่ง “$what” จึงไม่ได้เพิ่มอะไร';
  }

  @override
  String deckWrongAct(String what) {
    return 'คำสั่ง “$what” เขียนไม่ถูกต้อง';
  }

  @override
  String deckSamePage(String what) {
    return 'มีสองหน้าที่ชื่อ “$what” เหมือนกัน';
  }

  @override
  String deckNotAllowed(String name, String what) {
    return '$name ยังไม่ได้อนุญาต: $what';
  }

  @override
  String deckNoPage(String what) {
    return 'ไม่มีหน้า “$what”';
  }

  @override
  String deckAway(String name) {
    return '$name ไม่ได้เชื่อมต่ออยู่';
  }

  @override
  String get deckEmpty => 'หน้านี้ยังไม่มีปุ่ม';

  @override
  String get deckMoveHow => 'แตะปุ่มเพื่อแก้ไข กดค้างแล้วลากเพื่อย้ายที่';

  @override
  String get deckNewButton => 'เพิ่มปุ่ม';

  @override
  String get deckNoName => 'ปุ่มไม่มีชื่อ';

  @override
  String get deckEditButton => 'แก้ไขปุ่ม';

  @override
  String get deckEditPage => 'ชื่อและโปรแกรมของหน้านี้';

  @override
  String get deckEarlier => 'ย้ายไปก่อนหน้า';

  @override
  String get deckLater => 'ย้ายไปถัดไป';

  @override
  String get deckLabel => 'ชื่อบนปุ่ม';

  @override
  String get deckIcon => 'ไอคอน';

  @override
  String get deckColor => 'สี';

  @override
  String deckColorName(String color) {
    String _temp0 = intl.Intl.selectLogic(color, {
      'blue': 'น้ำเงิน',
      'teal': 'เขียว',
      'orange': 'ส้ม',
      'pink': 'ชมพู',
      'violet': 'ม่วง',
      'other': 'เทา',
    });
    return '$_temp0';
  }

  @override
  String get deckDoes => 'สิ่งที่ปุ่มนี้ทำ เรียงตามลำดับ';

  @override
  String get deckAddAct => 'เพิ่มคำสั่ง';

  @override
  String get deckAct => 'คำสั่ง';

  @override
  String deckKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'keys': 'กดปุ่มคีย์บอร์ด',
      'text': 'พิมพ์ข้อความ',
      'player': 'เพลงและวิดีโอ',
      'volume': 'ระดับเสียง',
      'power': 'ล็อกและปิดเครื่อง',
      'open': 'เปิดโปรแกรม ไฟล์ หรือเว็บ',
      'page': 'ไปหน้าอื่น',
      'wait': 'รอ',
      'other': 'สคริปต์',
    });
    return '$_temp0';
  }

  @override
  String get deckKindTitle => 'ชนิดคำสั่ง';

  @override
  String get deckChoose => 'สั่งให้ทำ';

  @override
  String get deckKey => 'ปุ่ม';

  @override
  String get deckKeyNone => 'เฉพาะปุ่มด้านบน';

  @override
  String get deckKeyMissing => 'เลือกอย่างน้อยหนึ่งปุ่ม';

  @override
  String get deckText => 'ข้อความ';

  @override
  String get deckMissing => 'ยังไม่ได้ใส่ หรือยาวเกินไป';

  @override
  String get deckLouder => 'เพิ่มเสียง';

  @override
  String get deckQuieter => 'ลดเสียง';

  @override
  String get deckVolumeTo => 'ตั้งเป็น';

  @override
  String get deckMute => 'ปิดหรือเปิดเสียง';

  @override
  String get deckPercent => 'เปอร์เซ็นต์';

  @override
  String get deckPercentWrong => 'ตั้งแต่ 0 ถึง 100';

  @override
  String get deckOfProgram => 'โปรแกรม (ไม่ใส่ก็ได้)';

  @override
  String get deckOfProgramHow =>
      'เว้นว่างไว้คือเสียงทั้งเครื่อง หรือใส่ชื่อโปรแกรม เช่น spotify';

  @override
  String get deckOpenWhat => 'โปรแกรม ไฟล์ โฟลเดอร์ หรือที่อยู่เว็บ';

  @override
  String get deckOpenHow =>
      'ตามชื่อบนคอมเครื่องนั้น เช่น notepad, firefox, /home/me/run.sh หรือ https://example.com';

  @override
  String get deckArguments => 'ตัวเลือกของโปรแกรม (ไม่ใส่ก็ได้)';

  @override
  String get deckPage => 'หน้า';

  @override
  String get deckSeconds => 'วินาที';

  @override
  String get deckSecondsWrong => 'ตั้งแต่ 0 ถึง 600';

  @override
  String get deckScript => 'สคริปต์';

  @override
  String get deckScriptHow =>
      'รันบนเครื่องนี้ และทำได้เท่าที่ปุ่มทำได้ หยุดเองเมื่อครบ 10 นาที';

  @override
  String get deckScriptFor => 'ค่าที่เครื่องนั้นไม่บอกจะเป็น ()';

  @override
  String scriptLine(int line, String why) {
    return 'บรรทัด $line: $why';
  }

  @override
  String deckSaysOpen(String what) {
    return 'เปิด $what';
  }

  @override
  String deckSaysPage(String what) {
    return 'ไปหน้า “$what”';
  }

  @override
  String deckSaysWait(String seconds) {
    return 'รอ $seconds วินาที';
  }

  @override
  String deckSaysVolume(String what) {
    return 'ระดับเสียง: $what';
  }

  @override
  String get deckPageName => 'ชื่อหน้า';

  @override
  String get deckPageNameWrong => 'ต้องมีชื่อ และไม่ซ้ำกับหน้าอื่น';

  @override
  String get deckProgram => 'โปรแกรม (ไม่ใส่ก็ได้)';

  @override
  String get deckProgramHow =>
      'หน้านี้จะขึ้นมาเองเมื่อโปรแกรมนี้อยู่หน้าสุดบนคอม';

  @override
  String get deckSeen => 'ที่เพิ่งอยู่หน้าสุด:';

  @override
  String get deckDeletePageBody => 'ปุ่มในหน้านี้จะหายไปด้วย';

  @override
  String get videoFormat => 'รูปแบบวิดีโอ';

  @override
  String get videoAutomatic => 'อัตโนมัติ';

  @override
  String get videoFormatHow =>
      'HEVC ให้ภาพเท่าเดิมโดยใช้ข้อมูลน้อยลง แบบอัตโนมัติจะใช้เมื่อชิปของทั้งสองเครื่องรองรับ ไม่อย่างนั้นใช้ H.264';

  @override
  String get viewWhatIos =>
      'เห็นทุกอย่างบนหน้าจอ รวมถึงข้อความและรหัสผ่านที่แสดงขึ้นมา และได้ยินเสียงที่แอปเล่น iOS จะถามคุณเมื่อมีเครื่องเริ่มดู และถามได้เฉพาะตอนที่เปิด Zero Link อยู่บนเครื่องนี้ ถ้าต้องการหยุด ให้แตะสัญลักษณ์สีแดงที่ขอบบนของหน้าจอ';

  @override
  String get controlWhatIos =>
      'แตะและพิมพ์ผ่านบลูทูธ เพราะ iOS ไม่ให้แอปไหนทำแทนได้ อีกเครื่องต้องอยู่ใกล้ ๆ และคุณต้องจับคู่ในการตั้งค่าบลูทูธของเครื่องนี้ก่อน';

  @override
  String get iosExtensionMissing =>
      'Zero Link ที่ติดตั้งอยู่นี้แสดงหน้าจอให้เครื่องอื่นดูไม่ได้ เพราะเครื่องมือที่ใช้ติดตั้งตัดบางส่วนของแอปออก ให้ติดตั้งไฟล์ .ipa ใหม่ และเลือก “Keep App Extensions” เมื่อ SideStore หรือ AltStore ถาม';

  @override
  String iphoneControl(String name) {
    return 'ควบคุม $name ผ่านบลูทูธ';
  }

  @override
  String get iphoneWhy =>
      'iOS ไม่ให้แอปไหนแตะหรือพิมพ์แทนได้ แต่รับจอสัมผัส เมาส์ และคีย์บอร์ดบลูทูธ เครื่องนี้จึงทำหน้าที่เป็นอุปกรณ์เหล่านั้น';

  @override
  String get iphoneStarting => 'กำลังเตรียมบลูทูธ…';

  @override
  String iphoneWaiting(String name) {
    return 'กำลังรอ $name…';
  }

  @override
  String iphonePair(String name, String own) {
    return 'บน $name เปิด การตั้งค่า > บลูทูธ แล้วแตะ “$own”';
  }

  @override
  String get iphoneZoom =>
      'ให้แตะได้ ต้องเปิด การตั้งค่า > การช่วยการเข้าถึง > ซูม บนเครื่องนั้น ถ้าหน้าจอขยายขึ้น ให้แตะสองครั้งด้วยสามนิ้ว';

  @override
  String iphonePointer(String mouse) {
    return 'ถ้าแตะแล้วไม่มีอะไรเกิดขึ้น ให้เปิด การตั้งค่า > การช่วยการเข้าถึง > สัมผัส > AssistiveTouch บนเครื่องนั้น แล้วเลือก “$mouse” ข้างภาพ';
  }

  @override
  String iphoneAgain(String own) {
    return 'ถ้ามี “$own” ในรายการแล้วแต่เชื่อมต่อไม่ได้ ให้เลือกลืมอุปกรณ์นี้บนเครื่องนั้น แล้วจับคู่ใหม่';
  }

  @override
  String iphoneAsks(String name) {
    return '$name แสดงตัวเลขนี้ใช่ไหม';
  }

  @override
  String iphoneAsksPlain(String name) {
    return 'มีอุปกรณ์ขอจับคู่ผ่านบลูทูธ ใช่ $name หรือไม่';
  }

  @override
  String iphoneConnected(String device) {
    return 'เชื่อมต่อกับ “$device” แล้ว การแตะและการพิมพ์จะไปที่เครื่องนั้น';
  }

  @override
  String get iphoneOff => 'บลูทูธปิดอยู่ เปิดแล้วลองอีกครั้ง';

  @override
  String get iphoneRefused =>
      'Zero Link ยังไม่ได้รับอนุญาตให้ใช้บลูทูธ ให้อนุญาต “อุปกรณ์ที่อยู่ใกล้เคียง” ในการตั้งค่าของเครื่องนี้ แล้วลองอีกครั้ง';

  @override
  String iphoneUnsupported(String name) {
    return 'บลูทูธของเครื่องนี้ทำหน้าที่เป็นคีย์บอร์ดไม่ได้ ให้ใช้คอมหรือเครื่อง Android เครื่องอื่นควบคุม $name';
  }

  @override
  String get iphoneFailed => 'เริ่มใช้บลูทูธไม่ได้';

  @override
  String iphoneNotFromHere(String name) {
    return 'iOS ไม่ให้แอปทำหน้าที่เป็นเมาส์และคีย์บอร์ดบลูทูธ ถ้าต้องการควบคุม $name ให้ใช้ Zero Link บน Windows, Linux หรือ Android';
  }

  @override
  String get iphoneAsMouse => 'ใช้เป็นเมาส์';

  @override
  String get iphoneAsFinger => 'ใช้แทนนิ้ว';

  @override
  String get iphoneGestures =>
      'แตะ: แตะตรงนั้น\nกดค้าง: กดค้างที่เครื่องนั้น\nกดค้างแล้วเลื่อน: ลาก\nเลื่อนสองนิ้ว: เลื่อนหน้า\nเลื่อนนิ้ว: เลื่อนภาพที่ซูมอยู่\nบีบหรือกางนิ้ว: ซูม';

  @override
  String get iphoneKeys =>
      'Win คือ Cmd บนเครื่องนั้น: Win+C คัดลอก กด Win อย่างเดียวไปหน้าแรก';

  @override
  String get guardTitle => 'คำถามผู้ดูแลระบบและหน้าจอลงชื่อเข้าใช้';

  @override
  String get guardHow =>
      'ให้อุปกรณ์ที่ควบคุมพีซีเครื่องนี้ กดยืนยันคำถามขอสิทธิ์ผู้ดูแลระบบของ Windows ใช้โปรแกรมที่เปิดด้วยสิทธิ์ผู้ดูแลระบบ และใช้หน้าจอล็อกกับหน้าจอลงชื่อเข้าใช้ได้ด้วย ใครที่ถืออุปกรณ์นั้นจะทำได้ทุกอย่างเหมือนผู้ดูแลเครื่องนี้ เมื่อเปิดจะติดตั้งบริการเล็ก ๆ ของ Windows เมื่อปิดจะลบออกให้';

  @override
  String get guardWhat =>
      'ใช้เมื่ออยากควบคุมคำถามขอสิทธิ์ผู้ดูแลระบบ โปรแกรมที่เปิดด้วยสิทธิ์ผู้ดูแลระบบ และหน้าจอล็อกจากอุปกรณ์อื่น ถ้าไม่ได้ใช้ ปิดไว้ดีกว่า';

  @override
  String get guardOn => 'เปิดใช้';

  @override
  String get guardPlace =>
      'ใช้ได้เมื่อติดตั้ง Zero Link ไว้ใน Program Files ซึ่งโปรแกรมอื่นแก้ไขไม่ได้ ให้เปิดตัวติดตั้งอีกครั้งแล้วใช้โฟลเดอร์ที่ตัวติดตั้งเลือกให้';

  @override
  String get guardNobody =>
      'ต้องอนุญาตให้อุปกรณ์ที่เชื่อมต่อดูและควบคุมพีซีเครื่องนี้ก่อน';

  @override
  String guardMay(String names) {
    return 'อนุญาตแล้ว: $names';
  }

  @override
  String guardAlso(String names) {
    return 'อนุญาต $names ด้วย';
  }

  @override
  String get guardNotChanged =>
      'ไม่มีอะไรเปลี่ยน เพราะคำถามของ Windows หรือของ Zero Link ถูกตอบว่าไม่';

  @override
  String protectedAsk(String name) {
    return '$name กำลังแสดงหน้าจอที่ Windows ป้องกันไว้ เช่น คำถามขอสิทธิ์ผู้ดูแลระบบ หรือหน้าจอล็อก การกดในหน้านี้อาจให้สิทธิ์เต็มที่กับโปรแกรมบนเครื่องนั้น ไปต่อเฉพาะเมื่อคุณรู้ว่ามันขึ้นมาเพราะอะไร';
  }

  @override
  String get protectedUse => 'ใช้หน้าจอนี้';

  @override
  String protectedUsed(String name) {
    return 'คุณกำลังใช้หน้าจอที่ Windows ป้องกันไว้ของ $name';
  }

  @override
  String get privacyPolicy => 'นโยบายความเป็นส่วนตัว';

  @override
  String get shellWhat =>
      'แอปฟรีชื่อ Shizuku ช่วยให้ Zero Link แตะและพิมพ์ที่เครื่องนี้ได้ เฉพาะตอนที่เครื่องที่คุณอนุญาตกำลังควบคุมอยู่ Android ไม่ให้สิทธิ์นี้กับแอปทั่วไป Shizuku เป็นตัวส่งต่อให้ โดยไม่ต้อง root';

  @override
  String get shellStepGet => 'ลง Shizuku จาก Google Play';

  @override
  String get shellStepDeveloper =>
      'เปิดการตั้งค่า Android › เกี่ยวกับโทรศัพท์ แล้วแตะ “หมายเลขบิลด์” (Build number) 7 ครั้ง จนขึ้นว่าคุณเป็นนักพัฒนาแอปแล้ว ทำครั้งเดียวพอ';

  @override
  String get shellStepWireless =>
      'ต่อ Wi-Fi ไว้ แล้วไปที่การตั้งค่า Android › ระบบ › ตัวเลือกสำหรับนักพัฒนาแอป เปิด “การแก้ไขข้อบกพร่องผ่าน Wi-Fi” (Wireless debugging)';

  @override
  String get shellStepPair =>
      'เปิดแอป Shizuku อนุญาตการแจ้งเตือน แล้วกด “Pairing” (จับคู่) ในหัวข้อ “Start via Wireless debugging” จากนั้นกลับไปแตะที่ชื่อ “การแก้ไขข้อบกพร่องผ่าน Wi-Fi” เลือก “จับคู่อุปกรณ์ด้วยรหัสการจับคู่” แล้วพิมพ์เลข 6 หลักลงในการแจ้งเตือนของ Shizuku ทำครั้งเดียวพอ';

  @override
  String get shellStepStart =>
      'ในแอป Shizuku กด “Start” (เริ่ม) รอจนขึ้นว่า Shizuku กำลังทำงาน';

  @override
  String get shellStepAllow => 'กลับมาหน้านี้ แล้วกด “อนุญาต Zero Link”';

  @override
  String get shellAgain =>
      'ทุกครั้งที่ปิดเปิดเครื่องนี้: แค่เปิดการแก้ไขข้อบกพร่องผ่าน Wi-Fi แล้วกด “Start” ใน Shizuku อีกรอบ';

  @override
  String get shellByComputer =>
      'Android 10 ลงไป หรือไม่มี Wi-Fi: เปิด “การแก้ไขข้อบกพร่องผ่าน USB” ในตัวเลือกสำหรับนักพัฒนาแอป เสียบสายเข้าคอมที่มี adb แล้วรันคำสั่งที่ Shizuku แสดงในหัวข้อ “Start by connecting to a computer”';

  @override
  String get shellMakers =>
      'ถ้า Shizuku ทำงานแล้วแต่แตะไม่ติด: Xiaomi ให้เปิด “USB debugging (Security settings)” เพิ่ม ส่วน OPPO, realme และ OnePlus ให้เปิด “Disable permission monitoring” ทั้งสองอยู่ในตัวเลือกสำหรับนักพัฒนาแอป';

  @override
  String get shellRuns => 'Shizuku ทำงานแล้ว เหลืออีกขั้นเดียว';

  @override
  String get shellDeveloper => 'เปิดตัวเลือกนักพัฒนา';

  @override
  String get shellGet => 'โหลด Shizuku';

  @override
  String get shellOpen => 'เปิด Shizuku';

  @override
  String get shellAsk => 'อนุญาต Zero Link';

  @override
  String get shellSetUp => 'ตั้งค่า Shizuku';

  @override
  String get checkReadNotices => 'อ่านการแจ้งเตือน';

  @override
  String get checkReadNoticesWhat =>
      'สิทธิ์เข้าถึงการแจ้งเตือน ใช้ส่งการแจ้งเตือนของเครื่องนี้ไปให้เครื่องที่คุณอนุญาต';

  @override
  String get consentAgree => 'ยอมรับและเปิดการตั้งค่า';

  @override
  String get controlConsentTitle => 'ให้ Zero Link แตะและพิมพ์ที่เครื่องนี้ไหม';

  @override
  String get controlConsentBody =>
      'Zero Link ใช้บริการการช่วยเหลือพิเศษของ Android เพื่อให้เครื่องที่คุณอนุญาตควบคุมเครื่องนี้ แตะ ปัด และพิมพ์ที่นี่ได้เท่านั้น ตอนพิมพ์จะอ่านช่องข้อความที่มีเคอร์เซอร์อยู่ สิ่งที่อ่านไม่ถูกบันทึก และไม่ถูกส่งให้เราหรือใครทั้งนั้น\n\nถ้าไม่เปิด อย่างอื่นยังใช้ได้ตามปกติ และปิดได้ทุกเมื่อในการตั้งค่าของ Android';

  @override
  String get noticesSetupWhat =>
      'Android เรียกสิ่งนี้ว่า “การเข้าถึงการแจ้งเตือน” ถ้ายังไม่อนุญาต เครื่องอื่นจะไม่เห็นอะไรเลย';

  @override
  String get noticesConsentTitle => 'ให้ Zero Link อ่านการแจ้งเตือนไหม';

  @override
  String get noticesConsentBody =>
      'Zero Link จะอ่านการแจ้งเตือนของแอปในเครื่องนี้ ได้แก่ ชื่อแอป หัวข้อ ข้อความ และไอคอน แล้วส่งแบบเข้ารหัสไปยังเครื่องที่คุณอนุญาตเรื่องนี้เท่านั้น และเฉพาะตอนที่เชื่อมต่อกันอยู่ เครื่องนั้นอ่าน ปิด และตอบข้อความได้\n\nไม่มีการบันทึก และไม่ส่งให้เราหรือใครทั้งนั้น คุณเลือกได้ว่าไม่ส่งของแอปไหน และปิดได้ทุกเมื่อในการตั้งค่าของ Android';

  @override
  String get noticesApps => 'เลือกแอป';

  @override
  String get noticesAppsHow =>
      'การแจ้งเตือนของแอปที่ปิดไว้จะไม่ออกจากเครื่องนี้ ส่วนเพลง การแจ้งเตือนที่ค้างอยู่ตลอด และที่แอปทำเครื่องหมายว่าเป็นความลับ จะไม่ถูกส่งเลย';

  @override
  String noticesSmsOff(String name) {
    return 'Android รุ่นนี้ไม่ซ่อนรหัส OTP จากแอป $name จึงปิดไว้จนกว่าคุณจะเปิดเอง';
  }

  @override
  String noticesOf(String name) {
    return 'การแจ้งเตือนของ $name';
  }

  @override
  String get noticesNone => 'ยังไม่มีการแจ้งเตือน ถ้ามีจะขึ้นที่นี่';

  @override
  String get noticesHere =>
      'ตอนที่เชื่อมต่อกันอยู่ คอมเครื่องนี้จะแสดงอันใหม่เป็นการแจ้งเตือนของตัวเองด้วย';

  @override
  String get noticeDismiss => 'ปิดที่เครื่องนั้น';

  @override
  String get noticeAnswer => 'ตอบ';

  @override
  String noticeAnswerTo(String name) {
    return 'ตอบ $name';
  }

  @override
  String get noticeSend => 'ส่ง';

  @override
  String get noticeFailed => 'ทำไม่สำเร็จ การแจ้งเตือนนี้อาจหายไปแล้ว';

  @override
  String get cameraOpen => 'ใช้กล้องและไมค์ของเครื่องนั้น';

  @override
  String cameraBe(String name) {
    return 'เป็นกล้องและไมค์ให้ $name';
  }

  @override
  String cameraBeHow(String setting, String name) {
    return 'กดแล้วจะเปิด “$setting” ให้ $name ด้วย ระหว่างใช้ เครื่องนี้จะบอกตลอด และหยุดได้ทันที';
  }

  @override
  String cameraAsked(String name) {
    return 'ถามที่ $name แล้ว ไปกดตกลงที่เครื่องนั้นได้เลย';
  }

  @override
  String cameraAskFailed(String name) {
    return 'ถาม $name ไม่ได้ ลองอีกครั้ง หรือเปิดกล้องจากหน้าของเครื่องนี้บน $name';
  }

  @override
  String cameraOffered(String name) {
    return '$name ขอเป็นกล้องของเครื่องนี้';
  }

  @override
  String get cameraOfferedHow =>
      'โปรแกรมในเครื่องนี้ เช่น โปรแกรมประชุม จะใช้กล้องและไมค์ของเครื่องนั้นได้';

  @override
  String get cameraUse => 'ใช้เป็นกล้อง';

  @override
  String cameraUsedBy(String name) {
    return '$name กำลังใช้กล้องหรือไมค์ของเครื่องนี้';
  }

  @override
  String cameraIs(String name) {
    return '$name เป็นกล้องของเครื่องนี้อยู่';
  }

  @override
  String get cameraStop => 'หยุดใช้กล้องและไมค์';

  @override
  String get cameraSwitch => 'กล้อง';

  @override
  String get microphoneSwitch => 'ไมค์';

  @override
  String cameraChoose(String name) {
    return 'ในโปรแกรมที่จะใช้ ให้เลือกชื่อ “$name”';
  }

  @override
  String cameraNoOutlet(String error) {
    return 'โปรแกรมอื่นยังใช้ไม่ได้: $error';
  }

  @override
  String get cameraFlip => 'สลับกล้องหน้าหลัง';

  @override
  String get cameraTurn => 'หมุนภาพ';

  @override
  String get cameraTorch => 'ไฟฉาย';

  @override
  String get cameraSize => 'ความละเอียด';

  @override
  String get cameraGoesOn =>
      'ปิดหน้านี้ได้ กล้องและไมค์ยังทำงานต่อจนกว่าจะกดหยุด';

  @override
  String get cameraNeeds =>
      'โปรแกรมบางตัวในเครื่องนี้อาจต้องลงอย่างอื่นเพิ่มก่อน จึงจะเห็นกล้องหรือไมค์นี้';

  @override
  String cameraWaiting(String name) {
    return 'รอภาพจาก $name ถ้าเครื่องนั้นถามสิทธิ์ใช้กล้อง ให้กดอนุญาต';
  }

  @override
  String cameraLate(String name) {
    return 'ยังไม่มีภาพจาก $name ลองเปิด Zero Link ให้อยู่บนหน้าจอเครื่องนั้น (iPad ต้องเปิดเต็มจอ) กดอนุญาตถ้าเครื่องถามเรื่องกล้อง และปิดแอปอื่นที่ใช้กล้องอยู่';
  }

  @override
  String get cameraFullScreen =>
      'iPad ให้ใช้กล้องได้เฉพาะแอปที่เปิดเต็มจอ เปิด Zero Link บนเครื่องนั้นให้เต็มจอ แล้วลองอีกครั้ง';

  @override
  String get cameraTaken =>
      'แอปอื่นในเครื่องนั้นใช้กล้องอยู่ ปิดแอปนั้นก่อน แล้วลองอีกครั้ง';

  @override
  String get cameraHot =>
      'เครื่องนั้นร้อนเกินไป ตอนนี้ยังใช้กล้องไม่ได้ พักให้เย็นลงก่อน แล้วลองอีกครั้ง';

  @override
  String get cameraRefused =>
      'เครื่องนั้นยังไม่ให้ Zero Link ใช้กล้อง ไปอนุญาตในการตั้งค่าของเครื่องนั้น แล้วลองอีกครั้ง';

  @override
  String get cameraSilent =>
      'ไม่มีภาพมาจากกล้อง ลองเปิด Zero Link บนเครื่องนั้นใหม่ ปิดแอปอื่นที่ใช้กล้อง แล้วลองอีกครั้ง';

  @override
  String get cameraOff => 'ปิดกล้องอยู่';

  @override
  String cameraNotAllowed(String name) {
    return '$name ยังไม่ให้เครื่องนี้ใช้กล้องและไมค์';
  }

  @override
  String cameraAllowHow(String name, String setting) {
    return 'เปิด Zero Link บน $name เลือกเครื่องนี้ แล้วเปิด “$setting”';
  }

  @override
  String cameraBusy(String name) {
    return 'คอมเครื่องอื่นกำลังใช้กล้องของ $name อยู่';
  }

  @override
  String cameraNotInFront(String name) {
    return 'เปิด Zero Link ให้อยู่บนหน้าจอของ $name แล้วลองอีกครั้ง';
  }

  @override
  String cameraStopped(String name) {
    return '$name หยุดให้ใช้กล้องและไมค์แล้ว';
  }

  @override
  String cameraFailed(String name) {
    return 'ใช้กล้องและไมค์ของ $name ไม่ได้';
  }

  @override
  String get checkPhoneCamera => 'ใช้มือถือเป็นกล้อง';

  @override
  String get checkPhoneCameraWhat =>
      'ส่งภาพจากมือถือไปยังโปรแกรมที่รับกล้องจาก PipeWire เช่น OBS';

  @override
  String get checkPhoneCameraWindows =>
      'ต้องใช้ Windows 11 และลงแอปนี้ด้วยตัวติดตั้ง ไม่ใช่แบบ zip';

  @override
  String get checkLoopback => 'กล้องจากมือถือในทุกโปรแกรม';

  @override
  String get checkLoopbackWhat =>
      'โปรแกรมอย่าง Zoom, Discord และ Chrome เห็นกล้องจากมือถือผ่านตัวนี้เท่านั้น';

  @override
  String get checkLoopbackWhy =>
      'เป็นโมดูลที่ต้องตรงกับเคอร์เนลของเครื่อง จึงไม่ได้แถมมากับแอป ลงแล้วให้เปิดเครื่องใหม่';

  @override
  String get checkCable => 'ใช้มือถือเป็นไมค์';

  @override
  String get checkCableWhat => 'ไมค์เสมือนที่แอปนี้ส่งเสียงจากมือถือเข้าไป';

  @override
  String get checkCableWhy =>
      'Windows ไม่มีไมค์เสมือนมาให้ ส่วนตัวนี้เป็นไดรเวอร์ของ VB-Audio ที่ต้องโหลดจากเว็บของเขาเอง ใช้ส่วนตัวได้ฟรี ถ้าใช้ในงานให้ดูเงื่อนไขของเขา';

  @override
  String get checkMicrophone => 'ไมค์';

  @override
  String get checkMicrophoneWhat =>
      'ใช้เมื่อเครื่องนี้เป็นไมค์ให้คอมที่คุณอนุญาต';

  @override
  String get clipboardTitleIos => 'รับคลิปบอร์ดอัตโนมัติ';

  @override
  String get clipboardWhatAndroid =>
      'คัดลอกข้อความหรือรูปบนเครื่องหนึ่ง แล้ววางบนอีกเครื่องได้ ต้องเปิดไว้ทั้งสองเครื่อง บน Android 10 ขึ้นไป สิ่งที่คัดลอกบนเครื่องนี้จะถูกส่งตอนเปิด Zero Link แต่ถ้าใช้แอปฟรี Shizuku จะส่งทันทีจากทุกแอป';

  @override
  String clipboardWhatIos(String button) {
    return 'สิ่งที่คัดลอกบนอีกเครื่องจะมาที่เครื่องนี้เองตอนเปิด Zero Link ต้องเปิดไว้ทั้งสองเครื่อง ถ้าจะส่งจากเครื่องนี้ ให้แตะ “$button” ถ้าไม่อยากให้ iOS ถามทุกครั้ง ไปที่หน้าของ Zero Link ในการตั้งค่า แล้วตั้ง “วางจากแอปอื่น” เป็น “อนุญาต”';
  }

  @override
  String get clipboardSetup =>
      'ตอนนี้จะส่งเมื่อเปิด Zero Link ถ้าอยากให้ส่งทันทีจากทุกแอป ให้ใช้แอปฟรีชื่อ Shizuku';

  @override
  String clipboardNotAllowed(String name, String setting) {
    return '$name ยังไม่รับคลิปบอร์ดจากเครื่องนี้ ให้เปิด Zero Link บน $name เลือกเครื่องนี้ แล้วเปิด “$setting”';
  }

  @override
  String get clipboardNothing =>
      'ไม่มีอะไรให้ส่ง คลิปบอร์ดไม่มีข้อความหรือรูป ใหญ่เกินไป หรือถูกระบุว่าเป็นความลับ';
}
