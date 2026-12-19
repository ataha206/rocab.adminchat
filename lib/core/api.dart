import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'session.dart';

class Conversation {
  final int userId;
  final String userType;
  final String name;
  final String? mobile;
  final String? city;
  final String lastMessage;
  final DateTime lastSentAt;
  final int unreadCount;

  /// A conversation that may not exist yet: opened from "رسالة جديدة".
  Conversation.start(UserSearchResult u)
      : userId = u.userId,
        userType = u.userType,
        name = u.name,
        mobile = u.mobile,
        city = u.city,
        lastMessage = '',
        lastSentAt = DateTime.now(),
        unreadCount = 0;

  Conversation.fromJson(Map<String, dynamic> j)
      : userId = (j['userId'] as num).toInt(),
        userType = j['userType'] as String,
        name = j['name'] as String? ?? '؟',
        mobile = j['mobile'] as String?,
        city = j['city'] as String?,
        lastMessage = j['lastMessage'] as String? ?? '',
        lastSentAt = DateTime.parse(j['lastSentAt'] as String),
        unreadCount = (j['unreadCount'] as num?)?.toInt() ?? 0;

  /// "المدينة • الهاتف" — whichever parts exist.
  String get details => [
        if (city != null && city!.isNotEmpty) city!,
        if (mobile != null && mobile!.isNotEmpty) mobile!,
      ].join(' • ');
}

/// A rider or driver found by GET /users/search (to start a new chat).
class UserSearchResult {
  final int userId;
  final String userType;
  final String name;
  final String? mobile;
  final String? city;
  /// Driver: plate number.
  final String? extra;

  bool get isDriver => userType == 'driver';

  UserSearchResult.fromJson(Map<String, dynamic> j)
      : userId = (j['userId'] as num).toInt(),
        userType = j['userType'] as String,
        name = j['name'] as String? ?? '؟',
        mobile = j['mobile'] as String?,
        city = j['city'] as String?,
        extra = j['extra'] as String?;
}

/// One rider ↔ driver block (GET /blocks). For a driver profile the entry is
/// a rider who blocked him; for a rider profile a driver he blocked.
class BlockEntry {
  final int riderId;
  final int driverId;
  final String name;
  final String? mobile;
  final String? city;
  final String? plate;
  final String? partner;

  BlockEntry.fromJson(Map<String, dynamic> j)
      : riderId = (j['riderId'] as num).toInt(),
        driverId = (j['driverId'] as num).toInt(),
        name = j['name'] as String? ?? '؟',
        mobile = j['mobile'] as String?,
        city = j['city'] as String?,
        plate = j['plate'] as String?,
        partner = j['partner'] as String?;
}

class ChatMessage {
  final int id;
  final String sender;
  final String message;
  /// Absolute URL of the attached image, if any.
  final String? imageUrl;
  final DateTime sentAt;
  /// For admin messages: whether the user has opened them (MessageRead).
  bool isRead;

  ChatMessage.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        sender = j['sender'] as String,
        message = j['message'] as String? ?? '',
        imageUrl = _resolveImageUrl(j['imageUrl'] as String?),
        sentAt = DateTime.parse(j['sentAt'] as String),
        isRead = j['isRead'] == true;

  bool get fromAdmin => sender == 'admin';
  bool get hasImage => imageUrl != null;

  /// Server stores "/uploads/…" (relative) so each client prefixes its own
  /// host; older rows with absolute URLs pass through unchanged.
  static String? _resolveImageUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return raw.startsWith('/') ? '${Session.apiBaseUrl}$raw' : raw;
  }
}

/// Profile card of a rider or driver (GET /user).
class UserProfile {
  final int userId;
  final String userType;
  final String name;
  final String? mobile;
  final String? email;
  final String? city;
  final String status;
  final bool isBlocked;
  final DateTime? joinedAt;
  final DateTime? lastRideAt;
  final DateTime? lastActivityAt;
  final double walletBalance;
  final double? bonusBalance;
  final DateTime? bonusExpiresAt;
  final String? currency;
  final int? points;
  final int? totalPoints;
  final String? classification;
  final String? appVersion;
  final String? device;
  final double? totalKm;
  final int ridesTotal;
  final int ridesCompleted;
  final int ridesCancelled;
  // Driver only.
  final String? vehiclePlate;
  final String? vehicleDescription;
  final String? vehicleType;
  final String? partner;
  final String? nationalId;
  final String? licenseNumber;
  final DateTime? licenseExpiresAt;
  /// Driver: wallet in debit and blocked by the billing code.
  final bool blockedForDebit;
  /// Driver: running subscription extension (تمديد الاشتراك), if any.
  final DateTime? extendedUntil;
  /// Driver: "يومي" / "شهري" / "مجاني".
  final String? billingType;

  bool get isDriver => userType == 'driver';

  UserProfile.fromJson(Map<String, dynamic> j)
      : userId = (j['userId'] as num).toInt(),
        userType = j['userType'] as String,
        name = j['name'] as String? ?? '؟',
        mobile = j['mobile'] as String?,
        email = j['email'] as String?,
        city = j['city'] as String?,
        status = j['status'] as String? ?? '—',
        isBlocked = j['isBlocked'] == true,
        joinedAt = _date(j['joinedAt']),
        lastRideAt = _date(j['lastRideAt']),
        lastActivityAt = _date(j['lastActivityAt']),
        walletBalance = (j['walletBalance'] as num?)?.toDouble() ?? 0,
        bonusBalance = (j['bonusBalance'] as num?)?.toDouble(),
        bonusExpiresAt = _date(j['bonusExpiresAt']),
        currency = j['currency'] as String?,
        points = (j['points'] as num?)?.toInt(),
        totalPoints = (j['totalPoints'] as num?)?.toInt(),
        classification = j['classification'] as String?,
        appVersion = j['appVersion'] as String?,
        device = j['device'] as String?,
        totalKm = (j['totalKm'] as num?)?.toDouble(),
        ridesTotal = (j['rides']?['total'] as num?)?.toInt() ?? 0,
        ridesCompleted = (j['rides']?['completed'] as num?)?.toInt() ?? 0,
        ridesCancelled = (j['rides']?['cancelled'] as num?)?.toInt() ?? 0,
        vehiclePlate = j['vehicle']?['plate'] as String?,
        vehicleDescription = j['vehicle']?['description'] as String?,
        vehicleType = j['vehicle']?['type'] as String?,
        partner = j['partner'] as String?,
        nationalId = j['nationalId'] as String?,
        licenseNumber = j['licenseNumber'] as String?,
        licenseExpiresAt = _date(j['licenseExpiresAt']),
        blockedForDebit = j['blockedForDebit'] == true,
        extendedUntil = _date(j['extendedUntil']),
        billingType = j['billingType'] as String?;
}

/// One ride as seen from the chatted user's side (GET /rides).
class UserRide {
  final int id;
  final DateTime? createdAt;
  final DateTime? endedAt;
  final DateTime? cancelledAt;
  final String statusCode;
  final String status;
  final String? pickAddress;
  final String? dropAddress;
  final double? amount;
  final double? paidAmount;
  final double? discount;
  final String? currency;
  final double? distanceKm;
  final String? duration;
  final String paymentMethod;
  final String? bookedFrom;
  final int? counterpartId;
  final String? counterpartName;
  final String? counterpartMobile;
  final double? rating;
  final String? cancelReason;
  final bool isScheduled;
  final DateTime? scheduledAt;

  bool get isCompleted => statusCode == 'E';
  bool get isCancelled => statusCode == 'C' || statusCode == 'R';

  UserRide.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        createdAt = _date(j['createdAt']),
        endedAt = _date(j['endedAt']),
        cancelledAt = _date(j['cancelledAt']),
        statusCode = (j['statusCode'] as String? ?? '').toUpperCase(),
        status = j['status'] as String? ?? '—',
        pickAddress = j['pickAddress'] as String?,
        dropAddress = j['dropAddress'] as String?,
        amount = (j['amount'] as num?)?.toDouble(),
        paidAmount = (j['paidAmount'] as num?)?.toDouble(),
        discount = (j['discount'] as num?)?.toDouble(),
        currency = j['currency'] as String?,
        distanceKm = (j['distanceKm'] as num?)?.toDouble(),
        duration = j['duration'] as String?,
        paymentMethod = j['paymentMethod'] as String? ?? '',
        bookedFrom = j['bookedFrom'] as String?,
        counterpartId = (j['counterpartId'] as num?)?.toInt(),
        counterpartName = j['counterpartName'] as String?,
        counterpartMobile = j['counterpartMobile'] as String?,
        rating = (j['rating'] as num?)?.toDouble(),
        cancelReason = j['cancelReason'] as String?,
        isScheduled = j['isScheduled'] == true,
        scheduledAt = _date(j['scheduledAt']);
}

/// One wallet movement (GET /wallet). Positive amount = credit.
class WalletEntry {
  final int id;
  final DateTime createdAt;
  final double amount;
  final double? balanceBefore;
  final double? balanceAfter;
  final String? type;
  final String? notes;
  final int? rideId;
  final bool isBonus;

  bool get isCredit => amount >= 0;

  WalletEntry.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        createdAt = DateTime.parse(j['createdAt'] as String),
        amount = (j['amount'] as num?)?.toDouble() ?? 0,
        balanceBefore = (j['balanceBefore'] as num?)?.toDouble(),
        balanceAfter = (j['balanceAfter'] as num?)?.toDouble(),
        type = j['type'] as String?,
        notes = j['notes'] as String?,
        rideId = (j['rideId'] as num?)?.toInt(),
        isBonus = j['isBonus'] == true;
}

/// One ride in full (GET /rides/{id}) — same data as the /admin/rides modal.
/// Most values arrive already formatted by the server (dates, money), so
/// they are kept as display strings.
class RideDetails {
  final Map<String, dynamic> trip;
  final Map<String, dynamic> rider;
  final Map<String, dynamic> driver;
  final Map<String, dynamic> invoice;
  final List<RideDispatch> dispatching;
  final List<RideChatLine> chat;
  final RideMapData map;

  RideDetails.fromJson(Map<String, dynamic> j)
      : trip = _map(j['trip']),
        rider = _map(j['rider']),
        driver = _map(j['driver']),
        invoice = _map(j['invoice']),
        map = RideMapData.fromJson(_map(j['map'])),
        dispatching = ((j['dispatching'] as List?) ?? const [])
            .map((e) => RideDispatch.fromJson(e as Map<String, dynamic>))
            .toList(),
        chat = ((j['chat'] as List?) ?? const [])
            .map((e) => RideChatLine.fromJson(e as Map<String, dynamic>))
            .toList();

  static Map<String, dynamic> _map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  /// Value as display text; null when missing, empty or "—".
  static String? text(Map<String, dynamic> m, String key) {
    final v = m[key];
    if (v == null) return null;
    final s = v is double
        ? (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2))
        : v.toString().trim();
    return s.isEmpty || s == '—' || s == '-' ? null : s;
  }
}

/// Map tab of the ride (same data as the /admin/rides map): labelled stops,
/// the driven GPS track and the routes suggested to the driver.
class RideMapData {
  final List<RideMapPoint> points;
  /// [lat, lng, driverStatus]: 3 = driving to the rider, 4 = on trip.
  final List<List<double>> path;
  final List<RideSuggestedRoute> suggestedRoutes;

  bool get isEmpty => points.isEmpty && path.length < 2 && suggestedRoutes.isEmpty;

  RideMapData.fromJson(Map<String, dynamic> j)
      : points = ((j['points'] as List?) ?? const [])
            .map((e) => RideMapPoint.fromJson(e as Map<String, dynamic>))
            .toList(),
        path = _coords(j['path']),
        suggestedRoutes = ((j['suggestedRoutes'] as List?) ?? const [])
            .map((e) => RideSuggestedRoute.fromJson(e as Map<String, dynamic>))
            .toList();

  static List<List<double>> _coords(dynamic v) => ((v as List?) ?? const [])
      .map((p) => (p as List).map((x) => (x as num).toDouble()).toList())
      .where((p) => p.length >= 2)
      .toList();
}

class RideMapPoint {
  /// R pickup, D drop, A accept, S start, E end, C cancel.
  final String label;
  final String title;
  final double lat;
  final double lng;
  RideMapPoint.fromJson(Map<String, dynamic> j)
      : label = j['label'] as String? ?? '',
        title = j['title'] as String? ?? '',
        lat = (j['lat'] as num).toDouble(),
        lng = (j['lng'] as num).toDouble();
}

class RideSuggestedRoute {
  /// "ToPickup" (car → rider) or "Trip" (rider → drop).
  final String routeKind;
  /// false = a later recalculation (drawn dashed).
  final bool isInitial;
  final List<List<double>> points;
  bool get isTrip => routeKind.toLowerCase() == 'trip';
  RideSuggestedRoute.fromJson(Map<String, dynamic> j)
      : routeKind = j['routeKind'] as String? ?? 'ToPickup',
        isInitial = j['isInitial'] != false,
        points = RideMapData._coords(j['points']);
}

class RideDispatch {
  final int driverId;
  final String? driverName;
  final String? time;
  final String statusCode;
  final String status;
  RideDispatch.fromJson(Map<String, dynamic> j)
      : driverId = (j['driverId'] as num?)?.toInt() ?? 0,
        driverName = j['driverName'] as String?,
        time = j['time'] as String?,
        statusCode = (j['statusCode'] ?? '').toString().trim(),
        status = j['status'] as String? ?? '—';
}

class RideChatLine {
  final bool fromDriver;
  final String message;
  final DateTime? time;
  RideChatLine.fromJson(Map<String, dynamic> j)
      : fromDriver = j['fromDriver'] == true,
        message = j['message'] as String? ?? '',
        time = _date(j['time']);
}

/// A pending driver signup request (GET /signups, GET /signups/{id}).
class SignupRequest {
  final int id;
  /// Null for requests older than the CreatedAt column.
  final DateTime? createdAt;
  final String name;
  final String mobile;
  final String? nationalId;
  final String? nationality;
  final String? birthdate;
  final String? gender;
  final String? city;
  final String? district;
  final String? plate;
  final String? vehicle;
  final String? licenseType;
  final bool isPtt;
  final bool isPending;
  final int? driverId;
  final String? rejectionReason;
  /// Photo types present: 1 personal, 2 ID, 3 vehicle, 5 driver licence, 6 vehicle licence.
  final List<int> images;

  SignupRequest.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        createdAt = _date(j['createdAt']),
        name = j['name'] as String? ?? '؟',
        mobile = j['mobile'] as String? ?? '',
        nationalId = j['nationalId'] as String?,
        nationality = j['nationality'] as String?,
        birthdate = j['birthdate'] as String?,
        gender = j['gender'] as String?,
        city = j['city'] as String?,
        district = j['district'] as String?,
        plate = j['plate'] as String?,
        vehicle = j['vehicle'] as String?,
        licenseType = j['licenseType'] as String?,
        isPtt = j['isPtt'] == true,
        isPending = j['isPending'] != false,
        driverId = (j['driverId'] as num?)?.toInt(),
        rejectionReason = j['rejectionReason'] as String?,
        images = ((j['images'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList();

  static String imageTitle(int type) => switch (type) {
        1 => 'صورة شخصية',
        2 => 'الهوية',
        3 => 'المركبة',
        5 => 'رخصة السائق',
        6 => 'رخصة المركبة',
        _ => 'صورة',
      };
}

class SignupPage {
  final int total;
  final List<SignupRequest> items;
  SignupPage.fromJson(Map<String, dynamic> j)
      : total = (j['total'] as num?)?.toInt() ?? 0,
        items = ((j['items'] as List?) ?? const [])
            .map((e) => SignupRequest.fromJson(e as Map<String, dynamic>))
            .toList();
}

class IdName {
  final int id;
  final String name;
  IdName.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        name = j['name'] as String? ?? '${j['id']}';
}

/// Partners and service types for the accept dialog.
class SignupOptions {
  final List<IdName> partners;
  final List<IdName> serviceTypes;
  SignupOptions.fromJson(Map<String, dynamic> j)
      : partners = ((j['partners'] as List?) ?? const [])
            .map((e) => IdName.fromJson(e as Map<String, dynamic>))
            .toList(),
        serviceTypes = ((j['serviceTypes'] as List?) ?? const [])
            .map((e) => IdName.fromJson(e as Map<String, dynamic>))
            .toList();
}

// ---- السائقون المحتملون (driver leads) ----

/// Lead statuses as the backend names them (DriverLeadService.Statuses).
const leadStatusLabels = {
  'lead': 'جديد',
  'contacted': 'تم التواصل',
  'interested': 'مهتم',
  'acquired': 'سجّل',
  'lost': 'غير مهتم',
  'not_applicable': 'غير مناسب',
};

/// Vehicle types (DriverLeadService.Types).
const leadTypeLabels = {
  'taxi': 'عمومي',
  'private': 'خصوصي',
  'vespa': 'فيزبا',
};

/// Contact-log channels an admin can add (DriverLeadService.Channels).
const leadChannelLabels = {
  'call': 'اتصال',
  'whatsapp': 'واتساب',
  'sms': 'SMS',
  'visit': 'زيارة',
  'note': 'ملاحظة',
};

String leadChannelLabel(String c) => switch (c) {
      'status' => 'تغيير الحالة',
      'system' => 'النظام',
      _ => leadChannelLabels[c] ?? c,
    };

class LeadContact {
  final String channel;
  final String? note;
  final DateTime? createdAt;
  final String? createdBy;
  LeadContact.fromJson(Map<String, dynamic> j)
      : channel = j['channel'] as String? ?? 'note',
        note = j['note'] as String?,
        createdAt = _date(j['createdAt']),
        createdBy = j['createdBy'] as String?;
}

class DriverLead {
  final int id;
  final String name;
  final String mobile;
  /// "taxi" | "private" | "vespa".
  final String driverType;
  final int? cityId;
  final String? city;
  String status;
  final String? source;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastContactAt;
  final DateTime? acquiredAt;
  final int? acquiredDriverId;
  final int? acquiredSignupId;
  /// Real contacts (calls, SMS, …) — list only.
  final int contacts;
  final LeadContact? lastContact;
  /// WhatsApp messages from this lead nobody has opened yet (list only).
  final int unreadWhatsApp;

  /// The lead's conversation in the WhatsApp inbox; null for an unusual number.
  String? get whatsAppKey => waKeyOfMobile(mobile);

  String get typeLabel => leadTypeLabels[driverType] ?? driverType;
  String get statusLabel => leadStatusLabels[status] ?? status;

  DriverLead.fromJson(Map<String, dynamic> j, {String? cityName})
      : id = (j['id'] as num).toInt(),
        name = j['name'] as String? ?? '؟',
        mobile = j['mobile'] as String? ?? '',
        driverType = j['driverType'] as String? ?? 'taxi',
        cityId = (j['cityId'] as num?)?.toInt(),
        city = j['city'] as String? ?? cityName,
        status = j['status'] as String? ?? 'lead',
        source = j['source'] as String?,
        notes = j['notes'] as String?,
        createdAt = _date(j['createdAt']),
        updatedAt = _date(j['updatedAt']),
        lastContactAt = _date(j['lastContactAt']),
        acquiredAt = _date(j['acquiredAt']),
        acquiredDriverId = (j['acquiredDriverId'] as num?)?.toInt(),
        acquiredSignupId = (j['acquiredSignupId'] as num?)?.toInt(),
        contacts = (j['contacts'] as num?)?.toInt() ?? 0,
        lastContact = j['lastContact'] is Map
            ? LeadContact.fromJson(Map<String, dynamic>.from(j['lastContact']))
            : null,
        unreadWhatsApp = (j['unreadWhatsApp'] as num?)?.toInt() ?? 0;
}

class DriverLeadPage {
  final int total;
  /// Per-status counts under every filter except the status itself.
  final Map<String, int> counts;
  final List<DriverLead> items;
  DriverLeadPage.fromJson(Map<String, dynamic> j)
      : total = (j['total'] as num?)?.toInt() ?? 0,
        counts = ((j['counts'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        items = ((j['items'] as List?) ?? const [])
            .map((e) => DriverLead.fromJson(e as Map<String, dynamic>))
            .toList();
}

class DriverLeadOptions {
  final List<IdName> cities;
  final List<String> sources;
  DriverLeadOptions.fromJson(Map<String, dynamic> j)
      : cities = ((j['cities'] as List?) ?? const [])
            .map((e) => IdName.fromJson(e as Map<String, dynamic>))
            .toList(),
        sources = ((j['sources'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
}

class DriverLeadFilter {
  final String query;
  /// null = all.
  final String? status;
  final String? type;
  final int? cityId;
  final String? source;
  const DriverLeadFilter(
      {this.query = '', this.status, this.type, this.cityId, this.source});

  /// Filters other than search and status (shown as a badge on the filter button).
  int get extraCount =>
      (type != null ? 1 : 0) + (cityId != null ? 1 : 0) + (source != null ? 1 : 0);
}

// ================================================================ WhatsApp

/// The last nine digits of a Palestinian mobile (5xxxxxxxx), the server's
/// conversation key for 970/972 numbers.
String? waKeyOfMobile(String mobile) {
  final digits = mobile.replaceAll(RegExp(r'\D'), '');
  return RegExp(r'^(?:00)?(?:97[02])?0?(5\d{8})$').firstMatch(digits)?.group(1);
}

/// Who a WhatsApp number belongs to; the ids are null when there is none.
class WaContact {
  final String key;
  /// Full number, country code first, without "+".
  final String waId;
  final String? name;
  final String? city;
  final int? leadId;
  final String? leadStatus;
  final int? driverId;
  final int? riderId;
  final bool canAddLead;

  /// For display: the mark keeps "+" in front inside Arabic text.
  String get number => '\u200E+$waId';
  String get title => name == null || name!.isEmpty ? number : name!;

  /// "سائق • راكب"; empty for a number we do not know.
  String get kinds => [
        if (driverId != null) 'سائق',
        if (leadId != null) 'سائق محتمل',
        if (riderId != null) 'راكب',
      ].join(' • ');

  /// [kinds], then the lead's status and the city.
  String get info => [
        kinds.isEmpty ? 'رقم غير مسجّل عندنا' : kinds,
        if (leadStatus != null) leadStatusLabels[leadStatus] ?? leadStatus!,
        if ((city ?? '').isNotEmpty) city!,
      ].join(' • ');

  static int? _id(dynamic v) => v is Map ? (v['id'] as num?)?.toInt() : null;

  WaContact.fromJson(Map<String, dynamic> j)
      : key = j['key'] as String,
        waId = j['waId'] as String? ?? '',
        name = j['name'] as String?,
        city = j['city'] as String?,
        leadId = _id(j['lead']),
        leadStatus = (j['lead'] as Map?)?['status'] as String?,
        driverId = _id(j['driver']),
        riderId = _id(j['rider']),
        canAddLead = j['canAddLead'] == true;
}

class WaConversation {
  final String key;
  final int unread;
  final WaContact contact;
  final bool lastFromUs;
  final String lastBody;
  final DateTime? lastAt;
  WaConversation.fromJson(Map<String, dynamic> j)
      : key = j['key'] as String,
        unread = (j['unread'] as num?)?.toInt() ?? 0,
        contact = WaContact.fromJson(j['contact'] as Map<String, dynamic>),
        lastFromUs = (j['last'] as Map)['direction'] == 'out',
        lastBody = (j['last'] as Map)['body'] as String? ?? '',
        lastAt = _date((j['last'] as Map)['createdAt']);
}

class WaMessage {
  final int id;
  final bool fromUs;
  /// text, template, image, audio, video, document, sticker, …
  final String type;
  final String body;
  final bool hasMedia;
  final String? fileName;
  /// sending | sent | delivered | read | failed | received.
  final String status;
  final String? error;
  final DateTime? createdAt;
  final String? createdBy;
  final bool unseen;

  bool get isImage => hasMedia && (type == 'image' || type == 'sticker');
  bool get isAudio => hasMedia && type == 'audio';

  WaMessage.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        fromUs = j['direction'] == 'out',
        type = j['type'] as String? ?? 'text',
        body = j['body'] as String? ?? '',
        hasMedia = j['hasMedia'] == true,
        fileName = j['fileName'] as String?,
        status = j['status'] as String? ?? '',
        error = j['error'] as String?,
        createdAt = _date(j['createdAt']),
        createdBy = j['createdBy'] as String?,
        unseen = j['direction'] == 'in' && j['seenAt'] == null;
}

class WaChat {
  final WaContact contact;
  final List<WaMessage> messages;
  /// Free text is allowed only within 24 hours of the contact's last message.
  final bool canSendText;
  final DateTime? windowUntil;
  /// The opening message for a driver lead, as they will see it.
  final String? template;
  WaChat.fromJson(Map<String, dynamic> j)
      : contact = WaContact.fromJson(j['contact'] as Map<String, dynamic>),
        messages = ((j['messages'] as List?) ?? const [])
            .map((e) => WaMessage.fromJson(e as Map<String, dynamic>))
            .toList(),
        canSendText = j['canSendText'] == true,
        windowUntil = _date(j['windowUntil']),
        template = j['template'] as String?;
}

/// An approved template; [body] holds {{1}}…{{[variables]}}.
class WaTemplate {
  final String name;
  final String language;
  final String body;
  final int variables;
  WaTemplate.fromJson(Map<String, dynamic> j)
      : name = j['name'] as String,
        language = j['language'] as String? ?? 'ar',
        body = j['body'] as String? ?? '',
        variables = (j['variables'] as num?)?.toInt() ?? 0;

  /// The text with [values] in place; an empty value keeps its {{n}}.
  String fill(List<String> values) =>
      body.replaceAllMapped(RegExp(r'\{\{\s*(\d+)\s*\}\}'), (m) {
        final i = int.parse(m[1]!) - 1;
        return i >= 0 && i < values.length && values[i].isNotEmpty
            ? values[i]
            : m[0]!;
      });
}

/// A driver, lead or rider to write to.
class WaPerson {
  final String kind;
  final String name;
  final String mobile;
  WaPerson.fromJson(Map<String, dynamic> j)
      : kind = j['kind'] as String? ?? '',
        name = j['name'] as String? ?? '',
        mobile = j['mobile'] as String? ?? '';
}

DateTime? _date(dynamic v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

/// The saved bearer token is no longer accepted: the user has to sign in again.
class SessionExpiredException implements Exception {
  @override
  String toString() => 'انتهت صلاحية الجلسة، سجّل الدخول مرة أخرى';
}

/// HTTP client for api/v3/mobile/admin-chat.
class Api {
  /// Mirrors the backend limit (SupportChatService.MaxImageBytes).
  static const int maxImageBytes = 10 * 1024 * 1024;

  static Uri _u(String path, [Map<String, String>? q]) =>
      Uri.parse('${Session.apiBaseUrl}/api/v3/mobile/admin-chat$path')
          .replace(queryParameters: q);

  static Map<String, String> get _authHeader => {
        if (Session.token != null) 'Authorization': 'Bearer ${Session.token}',
      };

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        ..._authHeader,
      };

  static dynamic _decode(http.Response r) {
    final body = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    final hasError = body is Map && body['error'] != null;
    // A bare 401 (no error body) is the server rejecting our bearer token:
    // expired (30-day lifetime) or signed with another secret. Login failures
    // carry an error message and stay ordinary exceptions.
    if (r.statusCode == 401 && !hasError) throw SessionExpiredException();
    final msg = hasError ? _humanError(body['error'].toString()) : 'HTTP ${r.statusCode}';
    throw Exception(msg);
  }

  static String _humanError(String code) => switch (code) {
        'image_required' => 'لم يتم اختيار صورة',
        'image_too_large' => 'حجم الصورة أكبر من 10 ميغابايت',
        'invalid_image' => 'نوع الملف غير مدعوم (jpg, png, webp, gif, heic)',
        'user_not_found' => 'المستخدم غير موجود',
        'signup_not_found' => 'طلب الاشتراك غير موجود أو تمت معالجته',
        'ride_not_found' => 'الرحلة غير موجودة (قد تكون قديمة ومؤرشفة)',
        'lead_not_found' => 'السجل غير موجود (ربما حُذف)',
        _ => code,
      };

  static Future<void> login(String userName, String password) async {
    final r = await http.post(_u('/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userName': userName, 'password': password}));
    final j = _decode(r) as Map<String, dynamic>;
    await Session.save(j['token'] as String, j['userName'] as String);
  }

  static Future<List<Conversation>> conversations() async {
    final r = await http.get(_u('/conversations'), headers: _headers);
    return (_decode(r) as List)
        .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<ChatMessage>> messages(int userId, String userType) async {
    final r = await http.get(
        _u('/messages', {'userId': '$userId', 'userType': userType}),
        headers: _headers);
    return (_decode(r) as List)
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<void> send(int userId, String userType, String message) async {
    _decode(await http.post(_u('/send'),
        headers: _headers,
        body: jsonEncode(
            {'userId': userId, 'userType': userType, 'message': message})));
  }

  /// Uploads [image] with an optional [caption] as one message
  /// (multipart POST /send-image). Returns the created message.
  static Future<ChatMessage> sendImage(
      int userId, String userType, File image, String caption) async {
    if (await image.length() > maxImageBytes) {
      throw Exception(_humanError('image_too_large'));
    }
    final req = http.MultipartRequest('POST', _u('/send-image'))
      ..headers.addAll(_authHeader)
      ..fields['userId'] = '$userId'
      ..fields['userType'] = userType
      ..fields['caption'] = caption
      ..files.add(await http.MultipartFile.fromPath('image', image.path));
    final streamed = await req.send().timeout(const Duration(seconds: 90));
    final r = await http.Response.fromStream(streamed);
    return ChatMessage.fromJson(_decode(r) as Map<String, dynamic>);
  }

  /// Riders and drivers matching [query] (mobile in any format, name, plate
  /// or id) — to start a conversation with someone who has not written yet.
  static Future<List<UserSearchResult>> searchUsers(String query, {String? userType}) async {
    final r = await http.get(
        _u('/users/search', {
          'q': query,
          'userType': ?userType,
        }),
        headers: _headers);
    return (_decode(r) as List)
        .map((e) => UserSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ---- rider ↔ driver blocks ----

  /// Driver: riders who blocked him. Rider: drivers he blocked.
  static Future<List<BlockEntry>> blocks(int userId, String userType) async {
    final r = await http.get(
        _u('/blocks', {'userId': '$userId', 'userType': userType}),
        headers: _headers);
    return (_decode(r) as List)
        .map((e) => BlockEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<void> addBlock(int riderId, int driverId) async {
    _decode(await http.post(_u('/blocks'),
        headers: _headers,
        body: jsonEncode({'riderId': riderId, 'driverId': driverId})));
  }

  static Future<void> removeBlock(int riderId, int driverId) async {
    _decode(await http.post(_u('/blocks/remove'),
        headers: _headers,
        body: jsonEncode({'riderId': riderId, 'driverId': driverId})));
  }

  static Future<void> registerDevice(String pushToken) async {
    _decode(await http.post(_u('/register-device'),
        headers: _headers, body: jsonEncode({'pushToken': pushToken})));
  }

  static Future<void> seen(int userId, String userType) async {
    _decode(await http.post(_u('/seen'),
        headers: _headers,
        body: jsonEncode({'userId': userId, 'userType': userType})));
  }

  static Future<void> close(int userId, String userType) async {
    _decode(await http.post(_u('/close'),
        headers: _headers,
        body: jsonEncode({'userId': userId, 'userType': userType})));
  }

  // ---- user context (profile / rides / wallet) ----

  static Future<UserProfile> userProfile(int userId, String userType) async {
    final r = await http.get(
        _u('/user', {'userId': '$userId', 'userType': userType}),
        headers: _headers);
    return UserProfile.fromJson(_decode(r) as Map<String, dynamic>);
  }

  static Future<List<UserRide>> userRides(int userId, String userType,
      {int skip = 0, int take = 30}) async {
    final r = await http.get(
        _u('/rides', {
          'userId': '$userId',
          'userType': userType,
          'skip': '$skip',
          'take': '$take',
        }),
        headers: _headers);
    return (_decode(r) as List)
        .map((e) => UserRide.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<WalletEntry>> userWallet(int userId, String userType,
      {int skip = 0, int take = 30}) async {
    final r = await http.get(
        _u('/wallet', {
          'userId': '$userId',
          'userType': userType,
          'skip': '$skip',
          'take': '$take',
        }),
        headers: _headers);
    return (_decode(r) as List)
        .map((e) => WalletEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<RideDetails> rideDetails(int rideId) async {
    final r = await http.get(_u('/rides/$rideId'), headers: _headers);
    return RideDetails.fromJson(_decode(r) as Map<String, dynamic>);
  }

  /// تمديد الاشتراك: a debit-blocked driver may work for the next 24 hours.
  /// Returns the new end of the extension.
  static Future<DateTime?> extendDriverSubscription(int driverId) async {
    final j = _decode(await http.post(
        _u('/drivers/$driverId/extend-subscription'),
        headers: _headers)) as Map<String, dynamic>;
    return _date(j['extendedUntil']);
  }

  // ---- driver signup requests ----

  static Future<SignupPage> signups(
      {String? query, int skip = 0, int take = 30}) async {
    final r = await http.get(
        _u('/signups', {
          if (query != null && query.isNotEmpty) 'q': query,
          'skip': '$skip',
          'take': '$take',
        }),
        headers: _headers);
    return SignupPage.fromJson(_decode(r) as Map<String, dynamic>);
  }

  static Future<SignupRequest> signup(int id) async {
    final r = await http.get(_u('/signups/$id'), headers: _headers);
    return SignupRequest.fromJson(_decode(r) as Map<String, dynamic>);
  }

  /// URL + headers for Image.network: the image endpoint needs the bearer.
  static String signupImageUrl(int id, int imageType) =>
      _u('/signups/$id/image/$imageType').toString();
  static Map<String, String> get imageHeaders => _authHeader;

  static Future<SignupOptions> signupOptions() async {
    final r = await http.get(_u('/signups/options'), headers: _headers);
    return SignupOptions.fromJson(_decode(r) as Map<String, dynamic>);
  }

  /// [billingType]: 'D' daily, 'M' monthly, 'F' free (Drivers.BillingType).
  static Future<void> acceptSignup(
      int id, int partnerId, int serviceId, String billingType) async {
    _decode(await http
        .post(_u('/signups/$id/accept'),
            headers: _headers,
            body: jsonEncode({
              'partnerId': partnerId,
              'serviceId': serviceId,
              'billingType': billingType,
            }))
        .timeout(const Duration(seconds: 90)));
  }

  static Future<void> rejectSignup(int id, String reason) async {
    _decode(await http.post(_u('/signups/$id/reject'),
        headers: _headers, body: jsonEncode({'reason': reason})));
  }

  // ---- السائقون المحتملون (driver leads) ----

  static Future<DriverLeadPage> driverLeads(DriverLeadFilter f,
      {int page = 1, int pageSize = 30}) async {
    final r = await http.get(
        _u('/driver-leads', {
          if (f.query.isNotEmpty) 'q': f.query,
          'status': ?f.status,
          'type': ?f.type,
          if (f.cityId != null) 'cityId': '${f.cityId}',
          'source': ?f.source,
          'page': '$page',
          'pageSize': '$pageSize',
        }),
        headers: _headers);
    return DriverLeadPage.fromJson(_decode(r) as Map<String, dynamic>);
  }

  static Future<DriverLeadOptions> driverLeadOptions() async {
    final r = await http.get(_u('/driver-leads/options'), headers: _headers);
    return DriverLeadOptions.fromJson(_decode(r) as Map<String, dynamic>);
  }

  /// One lead with its full contact log, newest first.
  static Future<(DriverLead, List<LeadContact>)> driverLead(int id,
      {String? cityName}) async {
    final j = _decode(await http.get(_u('/driver-leads/$id'), headers: _headers))
        as Map<String, dynamic>;
    final lead = DriverLead.fromJson(
        Map<String, dynamic>.from(j['lead'] as Map), cityName: cityName);
    final contacts = ((j['contacts'] as List?) ?? const [])
        .map((e) => LeadContact.fromJson(e as Map<String, dynamic>))
        .toList();
    return (lead, contacts);
  }

  static Future<void> setDriverLeadStatus(int id, String status) async {
    _decode(await http.post(_u('/driver-leads/$id/status'),
        headers: _headers, body: jsonEncode({'status': status})));
  }

  /// Changes the vehicle type and/or city; [cityId] 0 clears the city.
  static Future<void> setDriverLeadTypeCity(int id,
      {String? type, int? cityId}) async {
    _decode(await http.post(_u('/driver-leads/$id/type-city'),
        headers: _headers,
        body: jsonEncode({'type': type, 'cityId': cityId})));
  }

  static Future<void> addDriverLeadContact(
      int id, String channel, String note) async {
    _decode(await http.post(_u('/driver-leads/$id/contacts'),
        headers: _headers,
        body: jsonEncode({'channel': channel, 'note': note})));
  }

  // ---- WhatsApp inbox ----

  /// Conversations, latest message first, and how many there are in all.
  static Future<(int, List<WaConversation>)> waConversations(
      {String query = '',
      bool unread = false,
      bool unanswered = false,
      int take = 50}) async {
    final j = _decode(await http.get(
        _u('/whatsapp', {
          'q': query,
          'unread': '$unread',
          'unanswered': '$unanswered',
          'take': '$take',
        }),
        headers: _headers)) as Map<String, dynamic>;
    return (
      (j['total'] as num).toInt(),
      (j['items'] as List)
          .map((e) => WaConversation.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  static Future<WaChat> waChat(String key) async => WaChat.fromJson(
      _decode(await http.get(_u('/whatsapp/$key'), headers: _headers))
          as Map<String, dynamic>);

  static Future<void> waSeen(String key) async {
    _decode(await http.post(_u('/whatsapp/$key/seen'), headers: _headers));
  }

  static Future<void> waSend(String key, String text) async {
    _decode(await http.post(_u('/whatsapp/$key'),
        headers: _headers, body: jsonEncode({'text': text})));
  }

  /// WhatsApp's limit for the text under an image.
  static const int waMaxCaption = 1024;

  /// A JPG or PNG up to 5 MB (the server checks), within the 24 hours.
  static Future<void> waSendImage(String key, File image, String caption) async {
    final req = http.MultipartRequest('POST', _u('/whatsapp/$key/image'))
      ..headers.addAll(_authHeader)
      ..fields['caption'] = caption
      ..files.add(await http.MultipartFile.fromPath('image', image.path));
    final streamed = await req.send().timeout(const Duration(seconds: 90));
    _decode(await http.Response.fromStream(streamed));
  }

  /// Sends the opening message to a driver lead.
  static Future<void> waSendLeadTemplate(String key) async {
    _decode(await http.post(_u('/whatsapp/$key/template'), headers: _headers));
  }

  static Future<void> waAddLead(String key, String name, String type) async {
    _decode(await http.post(_u('/whatsapp/$key/lead'),
        headers: _headers,
        body: jsonEncode({'name': name, 'driverType': type})));
  }

  static Future<List<WaPerson>> waPeople(String query) async {
    final j = _decode(await http.get(_u('/whatsapp/people', {'q': query}),
        headers: _headers)) as Map<String, dynamic>;
    return (j['items'] as List)
        .map((e) => WaPerson.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<WaTemplate>> waTemplates() async {
    final j = _decode(
            await http.get(_u('/whatsapp/templates'), headers: _headers))
        as Map<String, dynamic>;
    return (j['items'] as List)
        .map((e) => WaTemplate.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Sends an approved template to any number; returns the conversation key.
  static Future<String> waStart(
      String mobile, WaTemplate template, List<String> values) async {
    final j = _decode(await http.post(_u('/whatsapp/start'),
        headers: _headers,
        body: jsonEncode({
          'mobile': mobile,
          'template': template.name,
          'language': template.language,
          'values': values,
        }))) as Map<String, dynamic>;
    return j['key'] as String;
  }

  static String waMediaUrl(int messageId) =>
      _u('/whatsapp/media/$messageId').toString();

  /// For widgets that load a private URL themselves (Image.network).
  static Map<String, String> get authHeader => _authHeader;

  static Future<http.Response> waMedia(int messageId) async {
    final r = await http
        .get(Uri.parse(waMediaUrl(messageId)), headers: _authHeader)
        .timeout(const Duration(seconds: 90));
    if (r.statusCode != 200) _decode(r);
    return r;
  }
}
