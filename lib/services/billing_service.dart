import '../core/env.dart';

class BillingService {
  String buildPaystackCheckoutUrl({
    required String userId,
    required String email,
    required int amountNgn,
  }) {
    final ref = 'gnz_ps_${DateTime.now().millisecondsSinceEpoch}';
    final amountKobo = amountNgn * 100;
    return 'https://checkout.paystack.com/pay?key=${Env.paystackPublicKey}'
        '&email=${Uri.encodeComponent(email)}'
        '&amount=$amountKobo'
        '&reference=$ref'
        '&metadata=${Uri.encodeComponent('{"user_id":"$userId"}')}';
  }

  String buildFlutterwaveCheckoutUrl({
    required String userId,
    required String email,
    required int amountNgn,
  }) {
    final txRef = 'gnz_flw_${DateTime.now().millisecondsSinceEpoch}';
    return 'https://checkout.flutterwave.com/v3/hosted/pay?public_key=${Env.flutterwavePublicKey}'
        '&tx_ref=$txRef'
        '&amount=$amountNgn'
        '&currency=NGN'
        '&customer[email]=${Uri.encodeComponent(email)}'
        '&meta[user_id]=$userId';
  }
}
