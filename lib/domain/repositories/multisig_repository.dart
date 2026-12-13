import '../entities/multisig_approval_entity.dart';

abstract class MultiSigRepository {
  static const double dualAuthThresholdUsd = 5000.0;

  static bool requiresDualAuthorization(double usdEquivalentAmount) {
    return usdEquivalentAmount > dualAuthThresholdUsd;
  }

  Future<List<MultiSigApprovalEntity>> getApprovalQueue();

  Future<MultiSigApprovalEntity> createPendingApproval({
    required String recipientName,
    required String recipientHandle,
    required String currency,
    required double amount,
    required double usdEquivalent,
    required String memo,
    required String primaryOfficerName,
    required String primaryBiometricToken,
  });

  Future<MultiSigApprovalEntity> approveAndSettleBySecondOfficer({
    required String approvalId,
    required String secondOfficerName,
    required String secondOfficerBiometricToken,
    required String secondOfficerSignature,
  });

  Future<MultiSigApprovalEntity> rejectApproval({
    required String approvalId,
    required String secondOfficerName,
    required String reason,
  });
}
