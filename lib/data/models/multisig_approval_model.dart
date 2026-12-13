import '../../domain/entities/multisig_approval_entity.dart';

class MultiSigApprovalModel extends MultiSigApprovalEntity {
  const MultiSigApprovalModel({
    required super.id,
    required super.recipientName,
    required super.recipientHandle,
    required super.currency,
    required super.amount,
    required super.usdEquivalent,
    required super.memo,
    required super.primaryOfficerName,
    required super.primaryBiometricToken,
    super.secondOfficerName,
    super.secondOfficerBiometricToken,
    super.secondOfficerSignature,
    super.rejectionReason,
    required super.status,
    required super.createdAt,
    super.resolvedAt,
    super.settledTransactionId,
  });

  factory MultiSigApprovalModel.fromEntity(MultiSigApprovalEntity entity) {
    return MultiSigApprovalModel(
      id: entity.id,
      recipientName: entity.recipientName,
      recipientHandle: entity.recipientHandle,
      currency: entity.currency,
      amount: entity.amount,
      usdEquivalent: entity.usdEquivalent,
      memo: entity.memo,
      primaryOfficerName: entity.primaryOfficerName,
      primaryBiometricToken: entity.primaryBiometricToken,
      secondOfficerName: entity.secondOfficerName,
      secondOfficerBiometricToken: entity.secondOfficerBiometricToken,
      secondOfficerSignature: entity.secondOfficerSignature,
      rejectionReason: entity.rejectionReason,
      status: entity.status,
      createdAt: entity.createdAt,
      resolvedAt: entity.resolvedAt,
      settledTransactionId: entity.settledTransactionId,
    );
  }

  factory MultiSigApprovalModel.fromMap(Map<String, dynamic> map) {
    return MultiSigApprovalModel(
      id: map['id'] as String,
      recipientName: map['recipientName'] as String,
      recipientHandle: map['recipientHandle'] as String,
      currency: map['currency'] as String,
      amount: (map['amount'] as num).toDouble(),
      usdEquivalent: (map['usdEquivalent'] as num).toDouble(),
      memo: map['memo'] as String,
      primaryOfficerName: map['primaryOfficerName'] as String,
      primaryBiometricToken: map['primaryBiometricToken'] as String,
      secondOfficerName: map['secondOfficerName'] as String?,
      secondOfficerBiometricToken:
          map['secondOfficerBiometricToken'] as String?,
      secondOfficerSignature: map['secondOfficerSignature'] as String?,
      rejectionReason: map['rejectionReason'] as String?,
      status: MultiSigApprovalStatus.values.firstWhere(
        (e) => e.name == (map['status'] as String),
        orElse: () => MultiSigApprovalStatus.pendingSecondOfficer,
      ),
      createdAt: map['createdAt'] as int,
      resolvedAt: map['resolvedAt'] as int?,
      settledTransactionId: map['settledTransactionId'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'recipientName': recipientName,
      'recipientHandle': recipientHandle,
      'currency': currency,
      'amount': amount,
      'usdEquivalent': usdEquivalent,
      'memo': memo,
      'primaryOfficerName': primaryOfficerName,
      'primaryBiometricToken': primaryBiometricToken,
      'secondOfficerName': secondOfficerName,
      'secondOfficerBiometricToken': secondOfficerBiometricToken,
      'secondOfficerSignature': secondOfficerSignature,
      'rejectionReason': rejectionReason,
      'status': status.name,
      'createdAt': createdAt,
      'resolvedAt': resolvedAt,
      'settledTransactionId': settledTransactionId,
    };
  }
}
