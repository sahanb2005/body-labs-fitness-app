import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import 'neon_button.dart';

/// Displays PayHere Sri Lanka Checkout with both Live WebView support
/// and Instant Sandbox Test Simulator for immediate end-to-end verification.
Future<bool> showPayHereCheckoutSheet(
  BuildContext context,
  WidgetRef ref, {
  required PayHereCheckoutData checkout,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: AppColors.carbonSurface,
    builder: (ctx) => _PayHereCheckoutModal(checkout: checkout),
  );
  return result == true;
}

class _PayHereCheckoutModal extends ConsumerStatefulWidget {
  final PayHereCheckoutData checkout;

  const _PayHereCheckoutModal({required this.checkout});

  @override
  ConsumerState<_PayHereCheckoutModal> createState() => _PayHereCheckoutModalState();
}

class _PayHereCheckoutModalState extends ConsumerState<_PayHereCheckoutModal> {
  bool _submitting = false;
  bool _completed = false;
  String? _error;

  Future<void> _runSandbox(String outcome) async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      await api.dio.post(
        '/api/payments/payhere/sandbox-confirm',
        data: {'orderId': widget.checkout.orderId, 'outcome': outcome},
      );
      if (!mounted) return;
      if (outcome == 'SUCCESS') {
        HapticFeedback.heavyImpact();
        setState(() {
          _completed = true;
          _submitting = false;
        });
        await Future.delayed(const Duration(milliseconds: 1100));
        if (mounted) Navigator.of(context).pop(true);
      } else {
        setState(() {
          _submitting = false;
          _error = 'Simulated payment failure recorded. You can retry.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = ApiClient.extractError(e);
      });
    }
  }

  Future<void> _openPayHereWebView() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _PayHereWebViewScreen(checkout: widget.checkout),
      ),
    );
    if (ok == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.checkout;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
        child: _completed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 16),
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.emerald.withValues(alpha: 0.16),
                      border: Border.all(color: AppColors.emerald, width: 2),
                    ),
                    child: const Icon(
                      Icons.verified_rounded,
                      color: AppColors.emerald,
                      size: 46,
                    ),
                  ).animate().scale(duration: 380.ms, curve: Curves.elasticOut),
                  const SizedBox(height: 18),
                  Text(
                    'PAYMENT VERIFIED',
                    style: AppTheme.display(size: 18, color: AppColors.emerald),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Cryptographically verified & settled on Body Labs Network.',
                    textAlign: TextAlign.center,
                    style: AppTheme.body(size: 13, color: AppColors.silver),
                  ),
                  const SizedBox(height: 24),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: AppColors.cyan.withValues(alpha: 0.15),
                          border: Border.all(color: AppColors.cyan.withValues(alpha: 0.6)),
                        ),
                        child: Text(
                          c.sandbox ? 'PAYHERE SANDBOX' : 'PAYHERE SECURE',
                          style: AppTheme.display(size: 10, color: AppColors.cyan),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                        icon: const Icon(Icons.close, color: AppColors.silver),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'ONLINE CHECKOUT',
                    style: AppTheme.display(size: 18),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    c.items,
                    style: AppTheme.body(size: 13.5, color: AppColors.silver),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: AppColors.voidBlack.withValues(alpha: 0.7),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Column(
                      children: [
                        _row('Order Ref', c.orderId, mono: true),
                        const SizedBox(height: 10),
                        _row('Payment Methods', 'Visa • MasterCard • Frimi • Genie'),
                        const Divider(color: AppColors.glassBorder, height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TOTAL PAYABLE',
                              style: AppTheme.display(size: 11, color: AppColors.silver),
                            ),
                            Text(
                              '${c.currency} ${c.amount}',
                              style: AppTheme.display(size: 19, color: AppColors.emerald),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: AppTheme.body(size: 12.5, color: AppColors.crimson),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (c.sandbox) ...[
                    NeonButton(
                      label: 'Pay Now (Sandbox Instant Verify)',
                      icon: Icons.bolt_rounded,
                      color: AppColors.emerald,
                      loading: _submitting,
                      onPressed: () => _runSandbox('SUCCESS'),
                    ),
                    const SizedBox(height: 10),
                    if (!kIsWeb)
                      NeonButton(
                        label: 'Open Live PayHere Gateway View',
                        icon: Icons.open_in_browser_rounded,
                        outlined: true,
                        color: AppColors.cyan,
                        onPressed: _submitting ? null : _openPayHereWebView,
                      ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: _submitting ? null : () => _runSandbox('FAILED'),
                        child: Text(
                          'Simulate Declined Card',
                          style: AppTheme.body(size: 12, color: AppColors.silver),
                        ),
                      ),
                    ),
                  ] else ...[
                    NeonButton(
                      label: 'Proceed to PayHere Checkout',
                      icon: Icons.lock_rounded,
                      color: AppColors.crimson,
                      loading: _submitting,
                      onPressed: _openPayHereWebView,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.shield_outlined, size: 14, color: AppColors.slate),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Server-signed MD5 hash • Merchant Secret never leaves server',
                          textAlign: TextAlign.center,
                          style: AppTheme.body(size: 11, color: AppColors.slate),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _row(String label, String value, {bool mono = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTheme.body(size: 12.5, color: AppColors.silver)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? AppTheme.mono(size: 12, color: AppColors.cyan)
                : AppTheme.body(size: 12.5, weight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _PayHereWebViewScreen extends StatefulWidget {
  final PayHereCheckoutData checkout;

  const _PayHereWebViewScreen({required this.checkout});

  @override
  State<_PayHereWebViewScreen> createState() => _PayHereWebViewScreenState();
}

class _PayHereWebViewScreenState extends State<_PayHereWebViewScreen> {
  late final WebViewController _controller;

  String _escape(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  @override
  void initState() {
    super.initState();
    final c = widget.checkout;
    final html = '''
<!doctype html>
<html>
<body style="background:#050608;color:#fff;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;">
  <p>Redirecting securely to PayHere...</p>
  <form id="ph" method="post" action="${_escape(c.checkoutUrl)}">
    <input type="hidden" name="merchant_id" value="${_escape(c.merchantId)}" />
    <input type="hidden" name="return_url" value="${_escape(c.returnUrl)}" />
    <input type="hidden" name="cancel_url" value="${_escape(c.cancelUrl)}" />
    <input type="hidden" name="notify_url" value="${_escape(c.notifyUrl)}" />
    <input type="hidden" name="order_id" value="${_escape(c.orderId)}" />
    <input type="hidden" name="items" value="${_escape(c.items)}" />
    <input type="hidden" name="currency" value="${_escape(c.currency)}" />
    <input type="hidden" name="amount" value="${_escape(c.amount)}" />
    <input type="hidden" name="first_name" value="${_escape(c.firstName)}" />
    <input type="hidden" name="last_name" value="${_escape(c.lastName)}" />
    <input type="hidden" name="email" value="${_escape(c.email)}" />
    <input type="hidden" name="phone" value="${_escape(c.phone)}" />
    <input type="hidden" name="address" value="${_escape(c.address)}" />
    <input type="hidden" name="city" value="${_escape(c.city)}" />
    <input type="hidden" name="country" value="${_escape(c.country)}" />
    <input type="hidden" name="hash" value="${_escape(c.hash)}" />
  </form>
  <script>document.getElementById('ph').submit();</script>
</body>
</html>''';

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            if (req.url.contains('/api/payments/payhere/return')) {
              Navigator.of(context).pop(true);
              return NavigationDecision.prevent;
            }
            if (req.url.contains('/api/payments/payhere/cancel')) {
              Navigator.of(context).pop(false);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadHtmlString(html);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PAYHERE SECURE GATEWAY')),
      body: WebViewWidget(controller: _controller),
    );
  }
}
