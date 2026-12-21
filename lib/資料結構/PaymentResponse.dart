int _parseIntAmount(dynamic value) {
  if (value == null) return 0;
  if (value is int) return value;
  if (value is num) return value.round();
  return double.tryParse(value.toString().trim())?.round() ?? 0;
}

class PaymentFilterStudent {
  final String csNo;
  final String csNm;

  const PaymentFilterStudent({
    required this.csNo,
    required this.csNm,
  });

  factory PaymentFilterStudent.fromJson(Map<String, dynamic> json) {
    return PaymentFilterStudent(
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
    );
  }
}

class PaymentFilterMonth {
  final String month;
  final String monthNm;

  const PaymentFilterMonth({
    required this.month,
    required this.monthNm,
  });

  factory PaymentFilterMonth.fromJson(Map<String, dynamic> json) {
    return PaymentFilterMonth(
      month: (json['month'] ?? '').toString().trim(),
      monthNm: (json['monthNm'] ?? '').toString().trim(),
    );
  }
}

class PaymentFilterInvoiceType {
  final String invoiceType; // 'E' 電子發票, 'M' 手開發票
  final String invoiceTypeNm;

  const PaymentFilterInvoiceType({
    required this.invoiceType,
    required this.invoiceTypeNm,
  });

  factory PaymentFilterInvoiceType.fromJson(Map<String, dynamic> json) {
    return PaymentFilterInvoiceType(
      invoiceType: (json['invoiceType'] ?? '').toString().trim(),
      invoiceTypeNm: (json['invoiceTypeNm'] ?? '').toString().trim(),
    );
  }
}

class PaymentFilters {
  final int studentCount;
  final List<PaymentFilterStudent> students;
  final int monthCount;
  final List<PaymentFilterMonth> months;
  final int invoiceTypeCount;
  final List<PaymentFilterInvoiceType> invoiceTypes;

  const PaymentFilters({
    this.studentCount = 0,
    this.students = const [],
    this.monthCount = 0,
    this.months = const [],
    this.invoiceTypeCount = 0,
    this.invoiceTypes = const [],
  });

  factory PaymentFilters.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PaymentFilters();

    final studentsMap = json['students'] is Map
        ? Map<String, dynamic>.from(json['students'] as Map)
        : <String, dynamic>{};
    final monthsMap = json['months'] is Map
        ? Map<String, dynamic>.from(json['months'] as Map)
        : <String, dynamic>{};
    final invoiceTypesMap = json['invoiceTypes'] is Map
        ? Map<String, dynamic>.from(json['invoiceTypes'] as Map)
        : <String, dynamic>{};

    final rawStudents = studentsMap['items'];
    final List<PaymentFilterStudent> students = rawStudents is List
        ? rawStudents
        .whereType()
        .map((e) => PaymentFilterStudent.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <PaymentFilterStudent>[];

    final rawMonths = monthsMap['items'];
    final List<PaymentFilterMonth> months = rawMonths is List
        ? rawMonths
        .whereType()
        .map((e) => PaymentFilterMonth.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <PaymentFilterMonth>[];

    final rawInvoiceTypes = invoiceTypesMap['items'];
    final List<PaymentFilterInvoiceType> invoiceTypes = rawInvoiceTypes is List
        ? rawInvoiceTypes
        .whereType()
        .map((e) =>
        PaymentFilterInvoiceType.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <PaymentFilterInvoiceType>[];

    return PaymentFilters(
      studentCount: _parseIntAmount(studentsMap['count'] ?? students.length),
      students: students,
      monthCount: _parseIntAmount(monthsMap['count'] ?? months.length),
      months: months,
      invoiceTypeCount:
      _parseIntAmount(invoiceTypesMap['count'] ?? invoiceTypes.length),
      invoiceTypes: invoiceTypes,
    );
  }
}

class PaymentFeeItem {
  final int? itemNo;
  final String itemNm;
  final int amount;

  const PaymentFeeItem({
    this.itemNo,
    required this.itemNm,
    required this.amount,
  });

  factory PaymentFeeItem.fromJson(Map<String, dynamic> json) {
    return PaymentFeeItem(
      itemNo: json['itemNo'] != null
          ? int.tryParse(json['itemNo'].toString())
          : null,
      itemNm: (json['itemNm'] ?? '').toString().trim(),
      amount: _parseIntAmount(json['amount']),
    );
  }
}

// ==========================================
// I. 待繳費列表 (GET /api/tutoring/payments/unpaid)
// ==========================================

class UnpaidMonthGroup {
  final String month;
  final String monthNm;
  final int amount;
  final List<PaymentFeeItem> items;

  const UnpaidMonthGroup({
    required this.month,
    required this.monthNm,
    required this.amount,
    this.items = const [],
  });

  factory UnpaidMonthGroup.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<PaymentFeeItem> items = rawItems is List
        ? rawItems
        .whereType()
        .map((e) => PaymentFeeItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <PaymentFeeItem>[];

    return UnpaidMonthGroup(
      month: (json['month'] ?? '').toString().trim(),
      monthNm: (json['monthNm'] ?? '').toString().trim(),
      amount: _parseIntAmount(json['amount']),
      items: items,
    );
  }
}

class UnpaidStudentGroup {
  final String csNo;
  final String csNm;
  final String depmNo;
  final List<UnpaidMonthGroup> months;

  const UnpaidStudentGroup({
    required this.csNo,
    required this.csNm,
    required this.depmNo,
    this.months = const [],
  });

  factory UnpaidStudentGroup.fromJson(Map<String, dynamic> json) {
    final rawMonths = json['months'];
    final List<UnpaidMonthGroup> months = rawMonths is List
        ? rawMonths
        .whereType()
        .map((e) => UnpaidMonthGroup.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <UnpaidMonthGroup>[];

    return UnpaidStudentGroup(
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
      depmNo: (json['depmNo'] ?? '').toString().trim(),
      months: months,
    );
  }
}

class UnpaidPaymentResponse {
  final bool success;
  final String message;
  final List<UnpaidStudentGroup> groups;
  final PaymentFilters filters;

  const UnpaidPaymentResponse({
    required this.success,
    this.message = '',
    this.groups = const [],
    this.filters = const PaymentFilters(),
  });

  factory UnpaidPaymentResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    final rawGroups = payload['groups'];
    final List<UnpaidStudentGroup> groups = rawGroups is List
        ? rawGroups
        .whereType()
        .map((e) =>
        UnpaidStudentGroup.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <UnpaidStudentGroup>[];

    final rawFilters = payload['filters'];
    final filters = PaymentFilters.fromJson(
      rawFilters is Map ? Map<String, dynamic>.from(rawFilters) : null,
    );

    return UnpaidPaymentResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      groups: groups,
      filters: filters,
    );
  }
}

// ==========================================
// II. 繳費歷史列表 (GET /api/tutoring/payments/history)
// ==========================================

class HistoryInvoiceItem {
  final String ivcNo;
  final String ivcDt;
  final int amount;
  final bool hasCarrier;
  final String? carrier;
  final List<PaymentFeeItem> items;

  const HistoryInvoiceItem({
    required this.ivcNo,
    required this.ivcDt,
    required this.amount,
    required this.hasCarrier,
    this.carrier,
    this.items = const [],
  });

  factory HistoryInvoiceItem.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<PaymentFeeItem> items = rawItems is List
        ? rawItems
        .whereType()
        .map((e) => PaymentFeeItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <PaymentFeeItem>[];

    final rawCarrier = json['carrier']?.toString().trim();
    return HistoryInvoiceItem(
      ivcNo: (json['ivcNo'] ?? '').toString().trim(),
      ivcDt: (json['ivcDt'] ?? '').toString().trim(),
      amount: _parseIntAmount(json['amount']),
      hasCarrier: json['hasCarrier'] == true ||
          json['hasCarrier']?.toString().toLowerCase() == 'true',
      carrier: (rawCarrier != null && rawCarrier.isNotEmpty) ? rawCarrier : null,
      items: items,
    );
  }
}

class HistoryInvoiceTypeGroup {
  final String invoiceType; // 'E' / 'M'
  final String invoiceTypeNm;
  final List<HistoryInvoiceItem> invoices;

  const HistoryInvoiceTypeGroup({
    required this.invoiceType,
    required this.invoiceTypeNm,
    this.invoices = const [],
  });

  factory HistoryInvoiceTypeGroup.fromJson(Map<String, dynamic> json) {
    final rawInvoices = json['invoices'];
    final List<HistoryInvoiceItem> invoices = rawInvoices is List
        ? rawInvoices
        .whereType()
        .map((e) =>
        HistoryInvoiceItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <HistoryInvoiceItem>[];

    return HistoryInvoiceTypeGroup(
      invoiceType: (json['invoiceType'] ?? '').toString().trim(),
      invoiceTypeNm: (json['invoiceTypeNm'] ?? '').toString().trim(),
      invoices: invoices,
    );
  }
}

class HistoryMonthGroup {
  final String month;
  final String monthNm;
  final List<HistoryInvoiceTypeGroup> invoiceGroups;

  const HistoryMonthGroup({
    required this.month,
    required this.monthNm,
    this.invoiceGroups = const [],
  });

  factory HistoryMonthGroup.fromJson(Map<String, dynamic> json) {
    final rawInvoiceGroups = json['invoiceGroups'];
    final List<HistoryInvoiceTypeGroup> invoiceGroups = rawInvoiceGroups is List
        ? rawInvoiceGroups
        .whereType()
        .map((e) =>
        HistoryInvoiceTypeGroup.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <HistoryInvoiceTypeGroup>[];

    return HistoryMonthGroup(
      month: (json['month'] ?? '').toString().trim(),
      monthNm: (json['monthNm'] ?? '').toString().trim(),
      invoiceGroups: invoiceGroups,
    );
  }
}

class HistoryStudentGroup {
  final String csNo;
  final String csNm;
  final String depmNo;
  final List<HistoryMonthGroup> months;

  const HistoryStudentGroup({
    required this.csNo,
    required this.csNm,
    required this.depmNo,
    this.months = const [],
  });

  factory HistoryStudentGroup.fromJson(Map<String, dynamic> json) {
    final rawMonths = json['months'];
    final List<HistoryMonthGroup> months = rawMonths is List
        ? rawMonths
        .whereType()
        .map((e) =>
        HistoryMonthGroup.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <HistoryMonthGroup>[];

    return HistoryStudentGroup(
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
      depmNo: (json['depmNo'] ?? '').toString().trim(),
      months: months,
    );
  }
}

class HistoryPaymentResponse {
  final bool success;
  final String message;
  final List<HistoryStudentGroup> groups;
  final PaymentFilters filters;

  const HistoryPaymentResponse({
    required this.success,
    this.message = '',
    this.groups = const [],
    this.filters = const PaymentFilters(),
  });

  factory HistoryPaymentResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    final rawGroups = payload['groups'];
    final List<HistoryStudentGroup> groups = rawGroups is List
        ? rawGroups
        .whereType()
        .map((e) =>
        HistoryStudentGroup.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <HistoryStudentGroup>[];

    final rawFilters = payload['filters'];
    final filters = PaymentFilters.fromJson(
      rawFilters is Map ? Map<String, dynamic>.from(rawFilters) : null,
    );

    return HistoryPaymentResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      groups: groups,
      filters: filters,
    );
  }
}
