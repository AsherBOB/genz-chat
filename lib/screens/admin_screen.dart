import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _supabase = Supabase.instance.client;
  int _users = 0;
  int _activeNumbers = 0;
  int _activeSubs = 0;
  int _aiRequestsToday = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    final since = DateTime.now().subtract(const Duration(hours: 24)).toIso8601String();
    final users = await _supabase.from('profiles').select('id');
    final nums = await _supabase.from('virtual_numbers').select('id').eq('status', 'active');
    final subs = await _supabase.from('subscriptions').select('id').eq('status', 'active');
    final ai = await _supabase.from('genesis_usage_logs').select('id').gte('created_at', since);

    if (!mounted) return;
    setState(() {
      _users = users.length;
      _activeNumbers = nums.length;
      _activeSubs = subs.length;
      _aiRequestsToday = ai.length;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('GNZ Admin Console')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : GridView.count(
              crossAxisCount: 2,
              padding: const EdgeInsets.all(16),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: [
                _metricCard('Total Users', '$_users'),
                _metricCard('Active Subs', '$_activeSubs'),
                _metricCard('Twilio Numbers', '$_activeNumbers'),
                _metricCard('GENESIS AI (24h)', '$_aiRequestsToday'),
              ],
            ),
    );
  }

  Widget _metricCard(String label, String value) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(value, style: const TextStyle(fontSize: 32, fontFamily: 'monospace', color: Color(0xFF38BDF8))),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Color(0xFF94A3B8))),
          ],
        ),
      ),
    );
  }
}
