import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../core/env.dart';
import '../services/billing_service.dart';

class SubscriptionScreen extends StatelessWidget {
  const SubscriptionScreen({super.key});

  void _openCheckout(BuildContext context, {required String provider, required int amountNgn}) {
    final user = Supabase.instance.client.auth.currentUser!;
    final billing = BillingService();
    final url = provider == 'paystack'
        ? billing.buildPaystackCheckoutUrl(
            userId: user.id,
            email: user.email ?? 'user@gnz.app',
            amountNgn: amountNgn,
          )
        : billing.buildFlutterwaveCheckoutUrl(
            userId: user.id,
            email: user.email ?? 'user@gnz.app',
            amountNgn: amountNgn,
          );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Checkout — ${provider.toUpperCase()}')),
          body: WebViewWidget(
            controller: WebViewController()
              ..setJavaScriptMode(JavaScriptMode.unrestricted)
              ..loadRequest(Uri.parse(url)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('GNZ Plans (NGN)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _planCard(
            title: 'Basic',
            price: '₦0 / month',
            features: const [
              'Phone / email sign-up',
              '1-on-1 & group text, voice notes & media',
              'FCM push notifications & basic GENESIS AI (25/day)',
            ],
          ),
          const SizedBox(height: 14),
          _planCard(
            title: 'Premium',
            price: '₦4,500 / month',
            highlight: true,
            features: const [
              '1 US, UK (GB), or Canada Twilio virtual number',
              'In-app WebRTC & Twilio VoIP calls + SMS',
              'Verified badge & exclusive @username',
              'E2EE Secret Chats with FLAG_SECURE',
              'Expanded GENESIS AI (250/day)',
            ],
            actions: [
              FilledButton(
                onPressed: () => _openCheckout(
                  context,
                  provider: 'paystack',
                  amountNgn: Env.premiumAmountNgn,
                ),
                child: const Text('Pay with Paystack'),
              ),
              OutlinedButton(
                onPressed: () => _openCheckout(
                  context,
                  provider: 'flutterwave',
                  amountNgn: Env.premiumAmountNgn,
                ),
                child: const Text('Pay with Flutterwave'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _planCard(
            title: 'Pro (Schema Ready)',
            price: '₦8,500 / month',
            features: const [
              '2GB file attachments & 500-member groups',
              'Custom themes, profile views & read-receipt control',
              '1,000 daily GENESIS AI prompts',
            ],
          ),
        ],
      ),
    );
  }

  Widget _planCard({
    required String title,
    required String price,
    required List<String> features,
    bool highlight = false,
    List<Widget> actions = const [],
  }) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: highlight ? const Color(0xFF38BDF8) : Colors.white12,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(price, style: const TextStyle(fontSize: 22, fontFamily: 'monospace', color: Color(0xFF38BDF8))),
            const SizedBox(height: 12),
            ...features.map((f) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text('• $f', style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
                )),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}
