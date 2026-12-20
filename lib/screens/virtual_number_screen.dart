import 'package:flutter/material.dart';
import '../models/virtual_number.dart';
import '../services/virtual_number_service.dart';
import '../services/voip_service.dart';
import 'call_screen.dart';

class VirtualNumberScreen extends StatefulWidget {
  const VirtualNumberScreen({super.key});

  @override
  State<VirtualNumberScreen> createState() => _VirtualNumberScreenState();
}

class _VirtualNumberScreenState extends State<VirtualNumberScreen> {
  final _service = VirtualNumberService();
  final _toCtrl = TextEditingController();
  final _smsCtrl = TextEditingController();
  VirtualNumber? _number;
  String _selectedCountry = 'US';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final num = await _service.fetchMyNumber();
    if (mounted) setState(() => _number = num);
  }

  Future<void> _provision() async {
    setState(() => _busy = true);
    try {
      final num = await _service.provision(_selectedCountry);
      if (mounted) setState(() => _number = num);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendSms() async {
    if (_toCtrl.text.trim().isEmpty || _smsCtrl.text.trim().isEmpty) return;
    await _service.sendSms(to: _toCtrl.text.trim(), body: _smsCtrl.text.trim());
    _smsCtrl.clear();
  }

  void _dial() {
    final target = _toCtrl.text.trim();
    if (target.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          peerName: target,
          destinationE164: target,
          mode: CallMode.twilioVoip,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Virtual Number & VoIP')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Notice: Third-party OTP verification codes (such as WhatsApp or banking apps) are not guaranteed on virtual numbers.',
              style: TextStyle(fontSize: 12, color: Color(0xFFFCD34D)),
            ),
          ),
          const SizedBox(height: 16),
          if (_number == null) ...[
            const Text('Choose Country (1 Active Number Included in Premium)'),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'US', label: Text('US +1')),
                ButtonSegment(value: 'UK', label: Text('UK +44')),
                ButtonSegment(value: 'CA', label: Text('Canada +1')),
              ],
              selected: {_selectedCountry},
              onSelectionChanged: (s) => setState(() => _selectedCountry = s.first),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _provision,
              child: Text(_busy ? 'Provisioning...' : 'Provision $_selectedCountry Number'),
            ),
          ] else ...[
            Card(
              child: ListTile(
                title: Text(
                  _number!.e164Number,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 20, fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${_number!.country} · Status: ${_number!.status.toUpperCase()}'),
                trailing: const Icon(Icons.phone_in_talk, color: Color(0xFF34D399)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _toCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Destination E.164 Number (e.g. +14155550199)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _number!.isActive ? _dial : null,
                    icon: const Icon(Icons.call),
                    label: const Text('Call via VoIP'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _smsCtrl,
                    decoration: const InputDecoration(labelText: 'Compose SMS'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(onPressed: _sendSms, icon: const Icon(Icons.send)),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Live SMS Log', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            StreamBuilder<List<SmsLog>>(
              stream: _service.streamSmsLogs(_number!.id),
              builder: (_, snap) {
                final logs = snap.data ?? [];
                return Column(
                  children: logs
                      .map((l) => ListTile(
                            dense: true,
                            leading: Icon(
                              l.direction == 'inbound' ? Icons.call_received : Icons.call_made,
                              color: l.direction == 'inbound' ? const Color(0xFF34D399) : const Color(0xFF38BDF8),
                            ),
                            title: Text(l.body),
                            subtitle: Text('${l.peerNumber} · ${l.direction}'),
                          ))
                      .toList(),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
