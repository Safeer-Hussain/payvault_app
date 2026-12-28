import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pay_vault/core/theme/app_theme.dart';
import 'package:pay_vault/core/theme/theme_controller.dart';
import 'package:pay_vault/presentation/adaptive_scaffold.dart';
import 'package:pay_vault/presentation/vault/cold_storage_controller.dart';
import 'package:pay_vault/presentation/vault/vault_controller.dart';
import 'package:pay_vault/presentation/cards/card_studio_controller.dart';
import 'package:pay_vault/presentation/transfers/multisig_controller.dart';
import 'package:pay_vault/presentation/transfers/transfer_controller.dart';
import 'package:pay_vault/presentation/ai_advisor/ai_advisor_controller.dart';
import 'package:pay_vault/presentation/analytics_ledger/ledger_controller.dart';
import 'package:pay_vault/presentation/analytics_ledger/subscription_controller.dart';
import 'package:pay_vault/presentation/settings_debug/debug_controller.dart';
import 'package:pay_vault/presentation/vault/widgets/cash_flow_chart.dart';
import 'package:pay_vault/presentation/vault/widgets/spare_change_vault_card.dart';
import 'package:pay_vault/presentation/analytics_ledger/widgets/weekly_burn_chart.dart';

import '../helpers/mock_repositories.dart';

void main() {
  setUp(() async {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final fakeVault = FakeVaultRepository();
    final fakeSavings = FakeSavingsVaultRepository();
    final fakeCard = FakeCardRepository();
    final fakeTransfer = FakeTransferRepository();
    final fakeAi = FakeAiAdvisorRepository();
    final fakeBiometric = FakeBiometricBridge(prefs);
    final fakeStatement = FakeStatementRepository();
    final fakeMultiSig = FakeMultiSigRepository(fakeVault, fakeTransfer);
    final fakeColdStorage = FakeColdStorageRepository();

    Get.put(ThemeController(prefs), permanent: true);
    final vaultController = Get.put(
      VaultController(fakeVault, fakeSavings),
      permanent: true,
    );
    await vaultController.loadVaultData();
    final coldStorageController = Get.put(
      ColdStorageController(fakeColdStorage, fakeVault, fakeBiometric),
      permanent: true,
    );
    await coldStorageController.loadBridgeData();
    Get.put(CardStudioController(fakeCard, fakeBiometric), permanent: true);
    Get.put(
      TransferController(fakeTransfer, fakeVault, fakeBiometric, fakeMultiSig),
      permanent: true,
    );
    final multiSigController = Get.put(
      MultiSigController(fakeMultiSig, fakeBiometric),
      permanent: true,
    );
    await multiSigController.loadApprovals();
    Get.put(
      AiAdvisorController(fakeAi, fakeVault, fakeTransfer),
      permanent: true,
    );
    Get.put(LedgerController(fakeTransfer, fakeStatement), permanent: true);
    final fakeSubscription = FakeSubscriptionRepository();
    Get.put(SubscriptionController(fakeSubscription), permanent: true);
    Get.put(DebugController(prefs, fakeVault), permanent: true);
    Get.put(fakeBiometric, permanent: true);
  });

  tearDown(() {
    Get.reset();
  });

  group('AdaptiveScaffold & Multi-Tab Widget Tests', () {
    testWidgets(
      'Zero duplicate Hero tag exceptions across the multi-tab shell',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        // Find initial Scaffold and verify Vault view is displayed
        expect(find.byType(AdaptiveScaffold), findsOneWidget);
        expect(find.text('EXECUTIVE VAULT'), findsOneWidget);

        // Verify FAB has unique tag and renders
        final fab = find.byType(FloatingActionButton);
        expect(fab, findsOneWidget);

        // Switch to Card Studio tab (index 1)
        await tester.tap(find.byIcon(Icons.credit_card_outlined));
        await tester.pumpAndSettle();
        expect(find.text('CARD STUDIO'), findsOneWidget);

        // Switch to Transfers tab (index 2)
        await tester.tap(find.byIcon(Icons.swap_horizontal_circle_outlined));
        await tester.pumpAndSettle();
        expect(find.text('SETTLEMENT ENGINE'), findsOneWidget);

        // Switch to Copilot tab (index 3)
        await tester.tap(find.byIcon(Icons.psychology_outlined));
        await tester.pumpAndSettle();
        expect(find.text('AI FINANCIAL COPILOT'), findsOneWidget);

        // Switch to Ledger tab (index 4)
        await tester.tap(find.byIcon(Icons.receipt_long_outlined));
        await tester.pumpAndSettle();
        expect(find.text('TRANSACTION LEDGER'), findsOneWidget);

        // Verify no duplicate Hero tag exceptions occurred
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Zero RenderFlex overflow errors on an 800x360 landscape viewport',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        // In landscape, NavigationRail should be active
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);

        // Verify no RenderFlex overflow
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Full-width charts render cleanly without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  CashFlowChart(),
                  SizedBox(height: 16),
                  WeeklyBurnChart(weeklyBurn: [1000, 1500, 800, 1200]),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CashFlowChart), findsOneWidget);
      expect(find.byType(WeeklyBurnChart), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'ThemeController switches between dark and light themes smoothly',
      (tester) async {
        final themeController = Get.find<ThemeController>();
        expect(themeController.isDarkMode, isTrue);

        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeController.themeMode.value,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        await themeController.toggleTheme();
        expect(themeController.isDarkMode, isFalse);

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SpareChangeVaultCard renders balance, APY chip, and allows toggling auto-roundup',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('High-Yield Spare Change Vault'), findsOneWidget);
        expect(find.text('4.5% APY'), findsOneWidget);
        expect(find.text('\$348.65'), findsOneWidget);

        final autoRoundupSwitch = find.descendant(
          of: find.byType(SpareChangeVaultCard),
          matching: find.byType(Switch),
        );
        expect(autoRoundupSwitch, findsOneWidget);
        await tester.tap(autoRoundupSwitch);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Opens Statement Export Sheet and launches verification certificate',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Ledger tab (index 4)
        await tester.tap(find.byIcon(Icons.receipt_long_outlined));
        await tester.pumpAndSettle();

        // Find and tap 'Export Statement'
        final exportBtn = find.text('Export Statement');
        expect(exportBtn, findsOneWidget);
        await tester.tap(exportBtn);
        await tester.pumpAndSettle();

        // Verify StatementExportSheet is presented
        expect(find.text('Export Cryptographic Statement'), findsOneWidget);
        expect(find.text('Generate & Export Sealed PDF'), findsOneWidget);

        // Tap Generate & Export Sealed PDF
        await tester.tap(find.text('Generate & Export Sealed PDF'));
        await tester.pumpAndSettle();

        // Verify StatementVerificationDialog opened with QR watermark & Seal
        expect(find.text('Cryptographic Seal Certificate'), findsOneWidget);
        expect(find.text('Cryptographic Seal Validated'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Opens Subscription Bot Sheet and toggles freeze status and cancellation dialog',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Ledger tab (index 4)
        await tester.tap(find.byIcon(Icons.receipt_long_outlined));
        await tester.pumpAndSettle();

        // Find Subscription Summary Card
        expect(find.text('AI SUBSCRIPTION CANCELLATION BOT'), findsOneWidget);

        // Tap 'Open Bot Terminal'
        final openBotBtn = find.text('Open Bot Terminal');
        expect(openBotBtn, findsOneWidget);
        await tester.tap(openBotBtn);
        await tester.pumpAndSettle();

        // Verify SubscriptionBotSheet opens
        expect(find.text('Subscription Cancellation Bot'), findsOneWidget);
        expect(find.text('Amazon Web Services'), findsOneWidget);
        expect(find.text('Bloomberg Professional'), findsOneWidget);

        // Find 'Hold / Freeze' for AWS and tap it
        final freezeBtn = find
            .widgetWithText(OutlinedButton, 'Hold / Freeze')
            .first;
        await tester.tap(freezeBtn);
        await tester.pumpAndSettle();

        // Verify status changes to 'Resume Mandate'
        expect(
          find.widgetWithText(OutlinedButton, 'Resume Mandate'),
          findsWidgets,
        );

        // Tap 'Cancel with Bot' for Bloomberg
        final cancelBtn = find
            .widgetWithText(ElevatedButton, 'Cancel with Bot')
            .first;
        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();

        // Verify CancellationNoticeDialog is presented
        expect(find.text('AI VENDOR CANCELLATION BOT'), findsOneWidget);
        expect(find.text('Transmit & Cancel Mandate'), findsOneWidget);

        // Tap Transmit & Cancel Mandate
        await tester.tap(find.text('Transmit & Cancel Mandate'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Displays Dual-Auth warning above \$5,000 and processes Multi-Sig co-sign in Approval Queue',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Transfers tab (index 2)
        await tester.tap(find.byIcon(Icons.swap_horizontal_circle_outlined));
        await tester.pumpAndSettle();
        expect(find.text('SETTLEMENT ENGINE'), findsOneWidget);

        // Verify pending banner in P2P Transfer tab
        expect(
          find.text('1 Business Transfer Awaiting Second Officer Co-Sign'),
          findsOneWidget,
        );

        // Enter amount > $5,000 into P2P amount input and verify warning + CTA text update
        final amountField = find.widgetWithText(TextField, '0.00');
        expect(amountField, findsOneWidget);
        await tester.enterText(amountField, '6500');
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Dual-Authorization Required:'),
          findsOneWidget,
        );
        expect(find.text('Queue for Multi-Sig Co-Sign'), findsOneWidget);

        // Navigate directly to Multi-Sig tab
        await tester.tap(find.text('Multi-Sig'));
        await tester.pumpAndSettle();

        expect(find.text('MULTI-SIG TREASURY GOVERNANCE'), findsOneWidget);
        expect(find.text('Meridian Semiconductor Corp'), findsOneWidget);
        expect(find.text('AWAITING CO-SIGNER'), findsOneWidget);

        // Tap Co-Sign & Settle as Second Officer
        final coSignBtn = find.widgetWithText(
          ElevatedButton,
          'Co-Sign & Settle',
        );
        expect(coSignBtn, findsOneWidget);
        await tester.tap(coSignBtn);
        await tester.pumpAndSettle();

        // Verify transitioned state to DUAL-AUTH SETTLED
        expect(find.text('AWAITING CO-SIGNER'), findsNothing);
        expect(find.text('DUAL-AUTH SETTLED'), findsNWidgets(2));

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Multi-Sig Approval Queue renders cleanly on 800x360 landscape viewport with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.swap_horizontal_circle_outlined));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Multi-Sig'));
        await tester.pumpAndSettle();

        expect(find.text('MULTI-SIG TREASURY GOVERNANCE'), findsOneWidget);
        expect(find.text('Meridian Semiconductor Corp'), findsOneWidget);

        // Open Reject dialog on landscape and reject transfer cleanly
        await tester.tap(find.widgetWithText(OutlinedButton, 'Reject'));
        await tester.pumpAndSettle();
        expect(find.text('Reject Multi-Sig Transfer'), findsOneWidget);

        await tester.tap(find.text('Confirm Rejection'));
        await tester.pumpAndSettle();

        expect(find.text('REJECTED BY OFFICER'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Opens Cold-Storage Bridge Sheet, derives key, signs offline, and converts crypto to fiat',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cold-Storage Crypto Bridge'), findsOneWidget);
        expect(find.text('WATCH-ONLY'), findsOneWidget);

        final openBtn = find.widgetWithText(ElevatedButton, 'Open Bridge');
        await tester.ensureVisible(openBtn);
        await tester.pumpAndSettle();
        await tester.tap(openBtn);
        await tester.pumpAndSettle();

        // Balances tab
        expect(find.text('Cold-Storage Bridge'), findsOneWidget);
        expect(find.text('Bitcoin'), findsOneWidget);
        expect(find.text('Ethereum'), findsOneWidget);
        expect(find.text('USD Coin'), findsOneWidget);

        // Key & Sign tab
        await tester.tap(find.text('Key & Sign'));
        await tester.pumpAndSettle();
        expect(find.text("m/84'/0'/0'/0/0"), findsOneWidget);

        final deriveBtn = find.widgetWithText(
          ElevatedButton,
          'Derive Next Key',
        );
        await tester.ensureVisible(deriveBtn);
        await tester.pumpAndSettle();
        await tester.tap(deriveBtn);
        await tester.pumpAndSettle();
        expect(find.text("m/84'/0'/0'/0/1"), findsOneWidget);

        final signBtn = find.widgetWithText(
          ElevatedButton,
          'Biometric Air-Gap Sign',
        );
        await tester.ensureVisible(signBtn);
        await tester.pumpAndSettle();
        await tester.tap(signBtn);
        await tester.pumpAndSettle();
        expect(find.text('LATEST AIR-GAPPED SIGNATURE'), findsOneWidget);

        // Converter tab
        await tester.tap(find.text('Converter'));
        await tester.pumpAndSettle();
        expect(find.text('CONVERT FROM'), findsOneWidget);
        expect(
          find.text('ESTIMATED OUTPUT (NET OF 0.15% SPREAD)'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Swap Direction'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Cold-Storage Bridge renders cleanly on 800x360 landscape viewport with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.darkTheme,
            home: const AdaptiveScaffold(),
          ),
        );
        await tester.pumpAndSettle();

        final openBtn = find.widgetWithText(ElevatedButton, 'Open Bridge');
        await tester.ensureVisible(openBtn);
        await tester.pumpAndSettle();
        await tester.tap(openBtn);
        await tester.pumpAndSettle();

        expect(find.text('Cold-Storage Bridge'), findsOneWidget);
        await tester.tap(find.text('Key & Sign'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Converter'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );
  });
}
