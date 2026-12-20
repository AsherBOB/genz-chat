class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const paystackPublicKey = String.fromEnvironment('PAYSTACK_PUBLIC_KEY');
  static const flutterwavePublicKey = String.fromEnvironment('FLUTTERWAVE_PUBLIC_KEY');

  static const genesisWebUrl = 'https://genesis-nnir.onrender.com/';
  static const premiumAmountNgn = 4500;
  static const proAmountNgn = 8500;

  static void validate() {
    assert(supabaseUrl.isNotEmpty, 'Missing --dart-define=SUPABASE_URL');
    assert(supabaseAnonKey.isNotEmpty, 'Missing --dart-define=SUPABASE_ANON_KEY');
  }
}
