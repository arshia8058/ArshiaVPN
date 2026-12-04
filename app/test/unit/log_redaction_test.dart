import 'package:flutter_test/flutter_test.dart';
import 'package:arshia_vpn/ui/logs_page.dart';

void main() {
  test('masks emails and public IPv4 addresses in copied logs', () {
    expect(
      redactLogForCopy(
        '14:05:09 INFO  signed in someone@example.com via 203.0.113.45:443',
      ),
      '14:05:09 INFO  signed in so****@… via 203.0.x.x:443',
    );
  });

  test('masks IPv6 addresses but not times or loopback', () {
    expect(
      redactLogForCopy('dial [2a02:6b8::1]:443 at 12:34:56'),
      'dial [2a02:…]:443 at 12:34:56',
    );
    expect(
      redactLogForCopy('2001:0db8:85a3:0000:0000:8a2e:0370:7334'),
      '2001:…',
    );
    expect(
      redactLogForCopy('listen 127.0.0.1:10810 0.0.0.0:1080 ::1'),
      'listen 127.0.0.1:10810 0.0.0.0:1080 ::1',
    );
  });

  test('leaves versions alone', () {
    expect(redactLogForCopy('version 2.5.0'), 'version 2.5.0');
  });
}
