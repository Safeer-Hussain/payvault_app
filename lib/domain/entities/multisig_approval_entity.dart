import 'package:intl/intl.dart';

enum MultiSigApprovalStatus {
  pendingSecondOfficer,
  approvedAndSettled,
  rejected,
}

class MultiSigApprovalEntity {
  final String id;
  final String recipientName;
  final String recipientHandle;
  final String currency;
  final double amount;
  final double usdEquivalent;
  final String memo;
  final String primaryOfficerName;
  final String primaryBiometricToken;
  final String? secondOfficerName;
  final String? secondOfficerBiometricToken;
  final String? secondOfficerSignature;
  final String? rejectionReason;
  final MultiSigApprovalStatus status;
  final int createdAt;
  final int? resolvedAt;
  final String? settledTransactionId;

  const MultiSigApprovalEntity({
    required this.id,
    required this.recipientName,
    required this.recipientHandle,
    required this.currency,
    required this.amount,
    required this.usdEquivalent,
    required this.memo,
    required this.primaryOfficerName,
    required this.primaryBiometricToken,
    this.secondOfficerName,
    this.secondOfficerBiometricToken,
    this.secondOfficerSignature,
    this.rejectionReason,
    required this.status,
    required this.createdAt,
    this.resolvedAt,
    this.settledTransactionId,
  });

  bool get isPending => status == MultiSigApprovalStatus.pendingSecondOfficer;
  bool get isApproved => status == MultiSigApprovalStatus.approvedAndSettled;
  bool get isRejected => status == MultiSigApprovalStatus.rejected;

  String get statusLabel {
    switch (status) {
      case MultiSigApprovalStatus.pendingSecondOfficer:
        return 'AWAITING CO-SIGNER';
      case MultiSigApprovalStatus.approvedAndSettled:
        return 'DUAL-AUTH SETTLED';
      case MultiSigApprovalStatus.rejected:
        return 'REJECTED BY OFFICER';
    }
  }

  String get formattedCreatedAt {
    final dt = DateTime.fromMillisecondsSinceEpoch(createdAt);
    return DateFormat('MMM dd, yyyy HH:mm').format(dt);
  }

  String get formattedResolvedAt {
    if (resolvedAt == null) return '-';
    final dt = DateTime.fromMillisecondsSinceEpoch(resolvedAt!);
    return DateFormat('MMM dd, yyyy HH:mm').format(dt);
  }

  MultiSigApprovalEntity copyWith({
    String? id,
    String? recipientName,
    String? recipientHandle,
    String? currency,
    double? amount,
    double? usdEquivalent,
    String? memo,
    String? primaryOfficerName,
    String? primaryBiometricToken,
    String? secondOfficerName,
    String? secondOfficerBiometricToken,
    String? secondOfficerSignature,
    String? rejectionReason,
    MultiSigApprovalStatus? status,
    int? createdAt,
    int? resolvedAt,
    String? settledTransactionId,
  }) {
    return MultiSigApprovalEntity(
      id: id ?? this.id,
      recipientName: recipientName ?? this.recipientName,
      recipientHandle: recipientHandle ?? this.recipientHandle,
      currency: currency ?? this.currency,
      amount: amount ?? this.amount,
      usdEquivalent: usdEquivalent ?? this.usdEquivalent,
      memo: memo ?? this.memo,
      primaryOfficerName: primaryOfficerName ?? this.primaryOfficerName,
      primaryBiometricToken:
          primaryBiometricToken ?? this.primaryBiometricToken,
      secondOfficerName: secondOfficerName ?? this.secondOfficerName,
      secondOfficerBiometricToken:
          secondOfficerBiometricToken ?? this.secondOfficerBiometricToken,
      secondOfficerSignature:
          secondOfficerSignature ?? this.secondOfficerSignature,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      settledTransactionId: settledTransactionId ?? this.settledTransactionId,
    );
  }
}
