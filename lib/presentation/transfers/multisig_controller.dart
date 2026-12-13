import 'package:get/get.dart';

import '../../core/platform/biometric_bridge.dart';
import '../../core/utils/app_feedback.dart';
import '../../domain/entities/multisig_approval_entity.dart';
import '../../domain/repositories/multisig_repository.dart';
import '../analytics_ledger/ledger_controller.dart';
import '../vault/vault_controller.dart';
import 'transfer_controller.dart';

class MultiSigController extends GetxController {
  final MultiSigRepository _multiSigRepository;
  final BiometricBridge _biometricBridge;

  MultiSigController(this._multiSigRepository, this._biometricBridge);

  final RxList<MultiSigApprovalEntity> approvals =
      <MultiSigApprovalEntity>[].obs;
  final RxBool isLoading = false.obs;
  final RxString processingApprovalId = ''.obs;
  final RxString selectedFilter = 'All'.obs;
  final RxString selectedSecondOfficer =
      'Elena Rostova (Treasury Director)'.obs;

  final List<String> availableOfficers = const [
    'Elena Rostova (Treasury Director)',
    'Marcus Vance (Chief Risk Officer)',
    'Dr. Aria Chen (VP Compliance)',
  ];

  final List<String> filterOptions = const [
    'All',
    'Pending',
    'Approved',
    'Rejected',
  ];

  @override
  void onInit() {
    super.onInit();
    loadApprovals();
  }

  List<MultiSigApprovalEntity> get filteredApprovals {
    switch (selectedFilter.value) {
      case 'Pending':
        return approvals.where((a) => a.isPending).toList();
      case 'Approved':
        return approvals.where((a) => a.isApproved).toList();
      case 'Rejected':
        return approvals.where((a) => a.isRejected).toList();
      default:
        return approvals.toList();
    }
  }

  int get pendingCount => approvals.where((a) => a.isPending).length;
  int get approvedCount => approvals.where((a) => a.isApproved).length;
  int get rejectedCount => approvals.where((a) => a.isRejected).length;

  double get pendingUsdVolume => approvals
      .where((a) => a.isPending)
      .fold(0.0, (sum, item) => sum + item.usdEquivalent);

  void setFilter(String filter) {
    selectedFilter.value = filter;
    update();
  }

  void selectSecondOfficer(String officer) {
    selectedSecondOfficer.value = officer;
    update();
  }

  Future<void> loadApprovals() async {
    isLoading.value = true;
    try {
      final list = await _multiSigRepository.getApprovalQueue();
      approvals.assignAll(list);
    } catch (e) {
      AppFeedback.showError(message: 'Failed to load approval queue: $e');
    } finally {
      isLoading.value = false;
      update();
    }
  }

  Future<bool> coSignAndApprove(MultiSigApprovalEntity item) async {
    if (!item.isPending) {
      AppFeedback.showWarning(
        message: 'Approval ${item.id} is already finalized',
      );
      return false;
    }

    processingApprovalId.value = item.id;
    try {
      final officer = selectedSecondOfficer.value;
      final authResult = await _biometricBridge.authenticate(
        title: 'Second Officer Biometric Co-Sign',
        reason:
            'Co-sign ${item.amount.toStringAsFixed(2)} ${item.currency} transfer to ${item.recipientName} as $officer',
      );

      if (!authResult.authenticated) {
        AppFeedback.showError(
          message: 'Second Officer biometric verification failed or cancelled',
        );
        return false;
      }

      final updated = await _multiSigRepository.approveAndSettleBySecondOfficer(
        approvalId: item.id,
        secondOfficerName: officer,
        secondOfficerBiometricToken: authResult.token,
        secondOfficerSignature: authResult.signature,
      );

      final idx = approvals.indexWhere((a) => a.id == item.id);
      if (idx != -1) {
        approvals[idx] = updated;
      } else {
        approvals.insert(0, updated);
      }

      await _syncDependentControllers();

      AppFeedback.showSuccess(
        title: 'Dual-Auth Settlement Complete',
        message:
            'Co-signed by $officer. Settled ${item.amount.toStringAsFixed(2)} ${item.currency} to ${item.recipientName}.',
      );
      return true;
    } catch (e) {
      AppFeedback.showError(message: 'Co-sign settlement failed: $e');
      return false;
    } finally {
      processingApprovalId.value = '';
      update();
    }
  }

  Future<bool> rejectTransfer(
    MultiSigApprovalEntity item, {
    required String reason,
  }) async {
    if (!item.isPending) {
      AppFeedback.showWarning(
        message: 'Approval ${item.id} is already finalized',
      );
      return false;
    }

    processingApprovalId.value = item.id;
    try {
      final officer = selectedSecondOfficer.value;
      final updated = await _multiSigRepository.rejectApproval(
        approvalId: item.id,
        secondOfficerName: officer,
        reason: reason,
      );

      final idx = approvals.indexWhere((a) => a.id == item.id);
      if (idx != -1) {
        approvals[idx] = updated;
      }

      AppFeedback.showWarning(
        title: 'Multi-Sig Transfer Rejected',
        message: 'Rejected by $officer. Vault funds remain securely intact.',
      );
      return true;
    } catch (e) {
      AppFeedback.showError(message: 'Rejection failed: $e');
      return false;
    } finally {
      processingApprovalId.value = '';
      update();
    }
  }

  Future<void> _syncDependentControllers() async {
    if (Get.isRegistered<VaultController>()) {
      await Get.find<VaultController>().loadVaultData();
    }
    if (Get.isRegistered<TransferController>()) {
      await Get.find<TransferController>().loadData();
    }
    if (Get.isRegistered<LedgerController>()) {
      await Get.find<LedgerController>().loadTransactions();
    }
  }
}
