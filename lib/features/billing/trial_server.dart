import 'dart:convert';
import 'dart:io';

class TrialServer {
  const TrialServer(this.address);
  final String address;

  static const configured = TrialServer(
    String.fromEnvironment('NUDGR_TRIAL_SERVER'),
  );

  bool get available {
    final uri = Uri.tryParse(address);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Future<bool> ready(String customer) => _send('ready', customer);
  Future<bool> stopRenewal(String customer) => _send('stop', customer);

  Future<bool> _send(String action, String customer) async {
    if (!available) return false;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      return await _post(
        client,
        action,
        customer,
      ).timeout(const Duration(seconds: 45));
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _post(HttpClient client, String action, String customer) async {
    final request = await client.postUrl(
      Uri.parse(address).resolve('/$action'),
    );
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'customer': customer}));
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode == HttpStatus.ok;
  }
}
