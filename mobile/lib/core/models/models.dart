class AppUser {
  final String id;
  final String username;
  final String? email;
  final String fullName;
  final String? phone;
  final String role; // "OWNER" | "CLIENT"
  final bool phoneVerified;
  final bool profileCompleted;
  final bool mustChangePassword;
  final String? bankName;
  final String? bankBranch;
  final String? bankAccountHolder;
  final String? bankAccountNumber;

  const AppUser({
    required this.id,
    required this.username,
    this.email,
    required this.fullName,
    this.phone,
    required this.role,
    this.phoneVerified = false,
    this.profileCompleted = true,
    this.mustChangePassword = false,
    this.bankName,
    this.bankBranch,
    this.bankAccountHolder,
    this.bankAccountNumber,
  });

  bool get isOwner => role == 'OWNER';
  bool get isClient => role == 'CLIENT';

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        username: j['username'] as String,
        email: j['email'] as String?,
        fullName: j['fullName'] as String,
        phone: j['phone'] as String?,
        role: j['role'] as String,
        phoneVerified: (j['phoneVerified'] as bool?) ?? false,
        profileCompleted: (j['profileCompleted'] as bool?) ?? true,
        mustChangePassword: (j['mustChangePassword'] as bool?) ?? false,
        bankName: j['bankName'] as String?,
        bankBranch: j['bankBranch'] as String?,
        bankAccountHolder: j['bankAccountHolder'] as String?,
        bankAccountNumber: j['bankAccountNumber'] as String?,
      );
}

class BranchStats {
  final int activeClients;
  final int coachesCount;
  final int paidCount;
  final int unpaidCount;
  final int revenueLkr;

  const BranchStats({
    this.activeClients = 0,
    this.coachesCount = 0,
    this.paidCount = 0,
    this.unpaidCount = 0,
    this.revenueLkr = 0,
  });

  factory BranchStats.fromJson(Map<String, dynamic> j) => BranchStats(
        activeClients: (j['activeClients'] as num?)?.toInt() ?? 0,
        coachesCount: (j['coachesCount'] as num?)?.toInt() ?? 0,
        paidCount: (j['paidCount'] as num?)?.toInt() ?? 0,
        unpaidCount: (j['unpaidCount'] as num?)?.toInt() ?? 0,
        revenueLkr: (j['revenueLkr'] as num?)?.toInt() ?? 0,
      );
}

class BranchModel {
  final String id;
  final String name;
  final String code;
  final String address;
  final String phone;
  final int defaultMonthlyFeeLkr;
  final int monthEndDueDay;
  final BranchStats? stats;

  const BranchModel({
    required this.id,
    required this.name,
    required this.code,
    required this.address,
    required this.phone,
    required this.defaultMonthlyFeeLkr,
    required this.monthEndDueDay,
    this.stats,
  });

  factory BranchModel.fromJson(Map<String, dynamic> j) => BranchModel(
        id: j['id'] as String,
        name: j['name'] as String,
        code: j['code'] as String,
        address: (j['address'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
        defaultMonthlyFeeLkr: (j['defaultMonthlyFeeLkr'] as num?)?.toInt() ?? 6500,
        monthEndDueDay: (j['monthEndDueDay'] as num?)?.toInt() ?? 28,
        stats: j['stats'] != null
            ? BranchStats.fromJson(j['stats'] as Map<String, dynamic>)
            : null,
      );
}

class ClientProfileModel {
  final String id;
  final String branchId;
  final String cardNumber;
  final String fullName;
  final String phone;
  final String? nicNumber;
  final String? emergencyContact;
  final int monthlyFeeLkr;
  final String status;
  final DateTime joinDate;
  final String? faceImageUrl;
  final BranchModel? branch;

  const ClientProfileModel({
    required this.id,
    required this.branchId,
    required this.cardNumber,
    required this.fullName,
    required this.phone,
    this.nicNumber,
    this.emergencyContact,
    required this.monthlyFeeLkr,
    required this.status,
    required this.joinDate,
    this.faceImageUrl,
    this.branch,
  });

  factory ClientProfileModel.fromJson(Map<String, dynamic> j) => ClientProfileModel(
        id: j['id'] as String,
        branchId: j['branchId'] as String,
        cardNumber: j['cardNumber'] as String,
        fullName: j['fullName'] as String,
        phone: j['phone'] as String,
        nicNumber: j['nicNumber'] as String?,
        emergencyContact: j['emergencyContact'] as String?,
        monthlyFeeLkr: (j['monthlyFeeLkr'] as num).toInt(),
        status: (j['status'] as String?) ?? 'ACTIVE',
        joinDate: DateTime.tryParse((j['joinDate'] as String?) ?? '') ?? DateTime.now(),
        faceImageUrl: j['faceImageUrl'] as String?,
        branch: j['branch'] != null
            ? BranchModel.fromJson(j['branch'] as Map<String, dynamic>)
            : null,
      );
}

class PaymentRecord {
  final String id;
  final int billingYear;
  final int billingMonth;
  final int amountLkr;
  final String method;
  final String status;
  final String receiptNo;
  final DateTime? paidAt;
  final String? notes;
  final String? clientName;
  final String? clientCardNumber;
  final String? clientId;
  final String? clientFaceImageUrl;
  final String? branchCode;

  const PaymentRecord({
    required this.id,
    required this.billingYear,
    required this.billingMonth,
    required this.amountLkr,
    required this.method,
    required this.status,
    required this.receiptNo,
    this.paidAt,
    this.notes,
    this.clientName,
    this.clientCardNumber,
    this.clientId,
    this.clientFaceImageUrl,
    this.branchCode,
  });

  factory PaymentRecord.fromJson(Map<String, dynamic> j) {
    final client = j['client'] as Map<String, dynamic>?;
    return PaymentRecord(
      id: j['id'] as String,
      billingYear: (j['billingYear'] as num).toInt(),
      billingMonth: (j['billingMonth'] as num).toInt(),
      amountLkr: (j['amountLkr'] as num).toInt(),
      method: j['method'] as String,
      status: (j['status'] as String?) ?? 'PAID',
      receiptNo: (j['receiptNo'] as String?) ?? '',
      paidAt: j['paidAt'] != null ? DateTime.tryParse(j['paidAt'] as String) : null,
      notes: j['notes'] as String?,
      clientId: client?['id'] as String?,
      clientName: client?['fullName'] as String?,
      clientCardNumber: client?['cardNumber'] as String?,
      clientFaceImageUrl: client?['faceImageUrl'] as String?,
      branchCode: (j['branchCode'] as String?) ?? (j['branch']?['code'] as String?),
    );
  }
}

class MonthMatrixItem {
  final int year;
  final int month;
  final bool paid;
  final String? method;
  final int? amountLkr;
  final DateTime? paidAt;
  final String? receiptNo;

  const MonthMatrixItem({
    required this.year,
    required this.month,
    required this.paid,
    this.method,
    this.amountLkr,
    this.paidAt,
    this.receiptNo,
  });

  factory MonthMatrixItem.fromJson(Map<String, dynamic> j) => MonthMatrixItem(
        year: (j['year'] as num).toInt(),
        month: (j['month'] as num).toInt(),
        paid: (j['paid'] as bool?) ?? false,
        method: j['method'] as String?,
        amountLkr: (j['amountLkr'] as num?)?.toInt(),
        paidAt: j['paidAt'] != null ? DateTime.tryParse(j['paidAt'] as String) : null,
        receiptNo: j['receiptNo'] as String?,
      );
}

class ClientSummary {
  final String id;
  final String branchId;
  final String branchName;
  final String branchCode;
  final String cardNumber;
  final String fullName;
  final String phone;
  final String username;
  final int monthlyFeeLkr;
  final String status;
  final DateTime joinDate;
  final String? faceImageUrl;
  final bool currentMonthPaid;
  final int totalPaymentsCount;

  const ClientSummary({
    required this.id,
    required this.branchId,
    required this.branchName,
    required this.branchCode,
    required this.cardNumber,
    required this.fullName,
    required this.phone,
    required this.username,
    required this.monthlyFeeLkr,
    required this.status,
    required this.joinDate,
    this.faceImageUrl,
    required this.currentMonthPaid,
    required this.totalPaymentsCount,
  });

  factory ClientSummary.fromJson(Map<String, dynamic> j) {
    final branch = j['branch'] as Map<String, dynamic>?;
    return ClientSummary(
      id: j['id'] as String,
      branchId: j['branchId'] as String,
      branchName: (branch?['name'] as String?) ?? '',
      branchCode: (branch?['code'] as String?) ?? '',
      cardNumber: j['cardNumber'] as String,
      fullName: j['fullName'] as String,
      phone: j['phone'] as String,
      username: (j['username'] as String?) ?? '',
      monthlyFeeLkr: (j['monthlyFeeLkr'] as num).toInt(),
      status: (j['status'] as String?) ?? 'ACTIVE',
      joinDate: DateTime.tryParse((j['joinDate'] as String?) ?? '') ?? DateTime.now(),
      faceImageUrl: j['faceImageUrl'] as String?,
      currentMonthPaid: (j['currentMonthPaid'] as bool?) ?? false,
      totalPaymentsCount: (j['totalPaymentsCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class ClientDetail {
  final String id;
  final String branchId;
  final String branchName;
  final String branchCode;
  final int monthEndDueDay;
  final String cardNumber;
  final String fullName;
  final String phone;
  final String? nicNumber;
  final String? emergencyContact;
  final String username;
  final int monthlyFeeLkr;
  final String status;
  final DateTime joinDate;
  final String? faceImageUrl;
  final bool currentMonthPaid;
  final List<MonthMatrixItem> yearMatrix;
  final List<PaymentRecord> payments;

  const ClientDetail({
    required this.id,
    required this.branchId,
    required this.branchName,
    required this.branchCode,
    required this.monthEndDueDay,
    required this.cardNumber,
    required this.fullName,
    required this.phone,
    this.nicNumber,
    this.emergencyContact,
    required this.username,
    required this.monthlyFeeLkr,
    required this.status,
    required this.joinDate,
    this.faceImageUrl,
    required this.currentMonthPaid,
    required this.yearMatrix,
    required this.payments,
  });

  factory ClientDetail.fromJson(Map<String, dynamic> j) {
    final branch = j['branch'] as Map<String, dynamic>?;
    return ClientDetail(
      id: j['id'] as String,
      branchId: j['branchId'] as String,
      branchName: (branch?['name'] as String?) ?? '',
      branchCode: (branch?['code'] as String?) ?? '',
      monthEndDueDay: (branch?['monthEndDueDay'] as num?)?.toInt() ?? 28,
      cardNumber: j['cardNumber'] as String,
      fullName: j['fullName'] as String,
      phone: j['phone'] as String,
      nicNumber: j['nicNumber'] as String?,
      emergencyContact: j['emergencyContact'] as String?,
      username: (j['username'] as String?) ?? '',
      monthlyFeeLkr: (j['monthlyFeeLkr'] as num).toInt(),
      status: (j['status'] as String?) ?? 'ACTIVE',
      joinDate: DateTime.tryParse((j['joinDate'] as String?) ?? '') ?? DateTime.now(),
      faceImageUrl: j['faceImageUrl'] as String?,
      currentMonthPaid: (j['currentMonthPaid'] as bool?) ?? false,
      yearMatrix: ((j['yearMatrix'] as List?) ?? [])
          .map((e) => MonthMatrixItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      payments: ((j['payments'] as List?) ?? [])
          .map((e) => PaymentRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class UnpaidMonthItem {
  final int year;
  final int month;
  final String label;

  const UnpaidMonthItem({
    required this.year,
    required this.month,
    required this.label,
  });

  factory UnpaidMonthItem.fromJson(Map<String, dynamic> j) => UnpaidMonthItem(
        year: (j['year'] as num).toInt(),
        month: (j['month'] as num).toInt(),
        label: j['label'] as String,
      );
}

class UnpaidClientItem {
  final String clientId;
  final String cardNumber;
  final String fullName;
  final String phone;
  final int monthlyFeeLkr;
  final String branchName;
  final String branchCode;
  final int branchDueDay;
  final String? faceImageUrl;
  final bool isPastDue;
  final int unpaidMonthsCount;
  final int totalDueLkr;
  final List<UnpaidMonthItem> unpaidMonths;

  const UnpaidClientItem({
    required this.clientId,
    required this.cardNumber,
    required this.fullName,
    required this.phone,
    required this.monthlyFeeLkr,
    required this.branchName,
    required this.branchCode,
    required this.branchDueDay,
    this.faceImageUrl,
    required this.isPastDue,
    required this.unpaidMonthsCount,
    required this.totalDueLkr,
    required this.unpaidMonths,
  });

  factory UnpaidClientItem.fromJson(Map<String, dynamic> j) {
    final branch = j['branch'] as Map<String, dynamic>?;
    return UnpaidClientItem(
      clientId: j['clientId'] as String,
      cardNumber: j['cardNumber'] as String,
      fullName: j['fullName'] as String,
      phone: j['phone'] as String,
      monthlyFeeLkr: (j['monthlyFeeLkr'] as num).toInt(),
      branchName: (branch?['name'] as String?) ?? '',
      branchCode: (branch?['code'] as String?) ?? '',
      branchDueDay: (branch?['monthEndDueDay'] as num?)?.toInt() ?? 28,
      faceImageUrl: j['faceImageUrl'] as String?,
      isPastDue: (j['isPastDue'] as bool?) ?? false,
      unpaidMonthsCount: (j['unpaidMonthsCount'] as num).toInt(),
      totalDueLkr: (j['totalDueLkr'] as num).toInt(),
      unpaidMonths: ((j['unpaidMonths'] as List?) ?? [])
          .map((e) => UnpaidMonthItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class DashboardData {
  final int billingYear;
  final int billingMonth;
  final int branchesCount;
  final int activeClients;
  final int paidCount;
  final int unpaidCount;
  final int collectionRatePercent;
  final int totalRevenueLkr;
  final int pendingRevenueLkr;
  final int cashLkr;
  final int cardLkr;
  final int onlineLkr;
  final int confirmedCoachBookings;
  final int upcomingEvents;
  final List<PaymentRecord> recentPayments;

  const DashboardData({
    required this.billingYear,
    required this.billingMonth,
    required this.branchesCount,
    required this.activeClients,
    required this.paidCount,
    required this.unpaidCount,
    required this.collectionRatePercent,
    required this.totalRevenueLkr,
    required this.pendingRevenueLkr,
    required this.cashLkr,
    required this.cardLkr,
    required this.onlineLkr,
    required this.confirmedCoachBookings,
    required this.upcomingEvents,
    required this.recentPayments,
  });

  factory DashboardData.fromJson(Map<String, dynamic> j) {
    final kpis = (j['kpis'] as Map<String, dynamic>?) ?? {};
    final breakdown = (kpis['methodBreakdown'] as Map<String, dynamic>?) ?? {};
    return DashboardData(
      billingYear: (j['billingYear'] as num).toInt(),
      billingMonth: (j['billingMonth'] as num).toInt(),
      branchesCount: (j['branchesCount'] as num?)?.toInt() ?? 0,
      activeClients: (kpis['activeClients'] as num?)?.toInt() ?? 0,
      paidCount: (kpis['paidCount'] as num?)?.toInt() ?? 0,
      unpaidCount: (kpis['unpaidCount'] as num?)?.toInt() ?? 0,
      collectionRatePercent: (kpis['collectionRatePercent'] as num?)?.toInt() ?? 0,
      totalRevenueLkr: (kpis['totalRevenueLkr'] as num?)?.toInt() ?? 0,
      pendingRevenueLkr: (kpis['pendingRevenueLkr'] as num?)?.toInt() ?? 0,
      cashLkr: (breakdown['cashLkr'] as num?)?.toInt() ?? 0,
      cardLkr: (breakdown['cardLkr'] as num?)?.toInt() ?? 0,
      onlineLkr: (breakdown['onlineLkr'] as num?)?.toInt() ?? 0,
      confirmedCoachBookings: (kpis['confirmedCoachBookings'] as num?)?.toInt() ?? 0,
      upcomingEvents: (kpis['upcomingEvents'] as num?)?.toInt() ?? 0,
      recentPayments: ((j['recentPayments'] as List?) ?? [])
          .map((e) => PaymentRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class CoachPackageModel {
  final String id;
  final String coachId;
  final String title;
  final String description;
  final int sessionsCount;
  final int durationMinutes;
  final int priceLkr;

  const CoachPackageModel({
    required this.id,
    required this.coachId,
    required this.title,
    required this.description,
    required this.sessionsCount,
    required this.durationMinutes,
    required this.priceLkr,
  });

  factory CoachPackageModel.fromJson(Map<String, dynamic> j) => CoachPackageModel(
        id: j['id'] as String,
        coachId: j['coachId'] as String,
        title: j['title'] as String,
        description: j['description'] as String,
        sessionsCount: (j['sessionsCount'] as num).toInt(),
        durationMinutes: (j['durationMinutes'] as num).toInt(),
        priceLkr: (j['priceLkr'] as num).toInt(),
      );
}

class CoachSlotModel {
  final String id;
  final String coachId;
  final String slotDate;
  final String startTime;
  final String endTime;
  final bool isBooked;

  const CoachSlotModel({
    required this.id,
    required this.coachId,
    required this.slotDate,
    required this.startTime,
    required this.endTime,
    required this.isBooked,
  });

  factory CoachSlotModel.fromJson(Map<String, dynamic> j) => CoachSlotModel(
        id: j['id'] as String,
        coachId: j['coachId'] as String,
        slotDate: j['slotDate'] as String,
        startTime: j['startTime'] as String,
        endTime: j['endTime'] as String,
        isBooked: (j['isBooked'] as bool?) ?? false,
      );
}

class CoachModel {
  final String id;
  final String branchId;
  final String branchName;
  final String name;
  final String specialty;
  final String bio;
  final int experienceYears;
  final String? photoUrl;
  final List<CoachPackageModel> packages;
  final List<CoachSlotModel> slots;

  const CoachModel({
    required this.id,
    required this.branchId,
    required this.branchName,
    required this.name,
    required this.specialty,
    required this.bio,
    required this.experienceYears,
    this.photoUrl,
    required this.packages,
    required this.slots,
  });

  factory CoachModel.fromJson(Map<String, dynamic> j) => CoachModel(
        id: j['id'] as String,
        branchId: j['branchId'] as String,
        branchName: (j['branch']?['name'] as String?) ?? '',
        name: j['name'] as String,
        specialty: j['specialty'] as String,
        bio: j['bio'] as String,
        experienceYears: (j['experienceYears'] as num?)?.toInt() ?? 1,
        photoUrl: j['photoUrl'] as String?,
        packages: ((j['packages'] as List?) ?? [])
            .map((e) => CoachPackageModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        slots: ((j['slots'] as List?) ?? [])
            .map((e) => CoachSlotModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class CoachBookingModel {
  final String id;
  final int amountLkr;
  final String status;
  final String? payhereOrderId;
  final String packageTitle;
  final String coachName;
  final String slotDate;
  final String startTime;
  final String endTime;
  final String? clientName;
  final String? clientCardNumber;
  final String? clientFaceImageUrl;
  final DateTime? confirmedAt;

  const CoachBookingModel({
    required this.id,
    required this.amountLkr,
    required this.status,
    this.payhereOrderId,
    required this.packageTitle,
    required this.coachName,
    required this.slotDate,
    required this.startTime,
    required this.endTime,
    this.clientName,
    this.clientCardNumber,
    this.clientFaceImageUrl,
    this.confirmedAt,
  });

  factory CoachBookingModel.fromJson(Map<String, dynamic> j) {
    final pkg = (j['package'] as Map<String, dynamic>?) ?? {};
    final coach = (pkg['coach'] as Map<String, dynamic>?) ?? {};
    final slot = (j['slot'] as Map<String, dynamic>?) ?? {};
    final client = j['client'] as Map<String, dynamic>?;
    return CoachBookingModel(
      id: j['id'] as String,
      amountLkr: (j['amountLkr'] as num).toInt(),
      status: j['status'] as String,
      payhereOrderId: j['payhereOrderId'] as String?,
      packageTitle: (pkg['title'] as String?) ?? '',
      coachName: (coach['name'] as String?) ?? '',
      slotDate: (slot['slotDate'] as String?) ?? '',
      startTime: (slot['startTime'] as String?) ?? '',
      endTime: (slot['endTime'] as String?) ?? '',
      clientName: client?['fullName'] as String?,
      clientCardNumber: client?['cardNumber'] as String?,
      clientFaceImageUrl: client?['faceImageUrl'] as String?,
      confirmedAt: j['confirmedAt'] != null
          ? DateTime.tryParse(j['confirmedAt'] as String)
          : null,
    );
  }
}

class GymEventModel {
  final String id;
  final String title;
  final String description;
  final String category;
  final DateTime eventDate;
  final String location;
  final int? maxCapacity;
  final String? branchName;
  final bool isNetworkWide;
  final String? bannerUrl;
  final int rsvpCount;
  final bool isGoing;

  const GymEventModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.eventDate,
    required this.location,
    this.maxCapacity,
    this.branchName,
    required this.isNetworkWide,
    this.bannerUrl,
    required this.rsvpCount,
    required this.isGoing,
  });

  factory GymEventModel.fromJson(Map<String, dynamic> j) => GymEventModel(
        id: j['id'] as String,
        title: j['title'] as String,
        description: j['description'] as String,
        category: (j['category'] as String?) ?? 'SPECIAL_EVENT',
        eventDate: DateTime.tryParse((j['eventDate'] as String?) ?? '') ?? DateTime.now(),
        location: (j['location'] as String?) ?? '',
        maxCapacity: (j['maxCapacity'] as num?)?.toInt(),
        branchName: j['branch']?['name'] as String?,
        isNetworkWide: (j['isNetworkWide'] as bool?) ?? (j['branch'] == null),
        bannerUrl: j['bannerUrl'] as String?,
        rsvpCount: (j['rsvpCount'] as num?)?.toInt() ?? 0,
        isGoing: (j['isGoing'] as bool?) ?? false,
      );
}

class PayHereCheckoutData {
  final bool sandbox;
  final String checkoutUrl;
  final String merchantId;
  final String returnUrl;
  final String cancelUrl;
  final String notifyUrl;
  final String orderId;
  final String items;
  final String currency;
  final String amount;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String address;
  final String city;
  final String country;
  final String hash;

  const PayHereCheckoutData({
    required this.sandbox,
    required this.checkoutUrl,
    required this.merchantId,
    required this.returnUrl,
    required this.cancelUrl,
    required this.notifyUrl,
    required this.orderId,
    required this.items,
    required this.currency,
    required this.amount,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.address,
    required this.city,
    required this.country,
    required this.hash,
  });

  factory PayHereCheckoutData.fromJson(Map<String, dynamic> j) => PayHereCheckoutData(
        sandbox: (j['sandbox'] as bool?) ?? true,
        checkoutUrl: j['checkoutUrl'] as String,
        merchantId: j['merchant_id'] as String,
        returnUrl: j['return_url'] as String,
        cancelUrl: j['cancel_url'] as String,
        notifyUrl: j['notify_url'] as String,
        orderId: j['order_id'] as String,
        items: j['items'] as String,
        currency: j['currency'] as String,
        amount: j['amount'] as String,
        firstName: j['first_name'] as String,
        lastName: j['last_name'] as String,
        email: j['email'] as String,
        phone: j['phone'] as String,
        address: j['address'] as String,
        city: j['city'] as String,
        country: j['country'] as String,
        hash: j['hash'] as String,
      );
}
