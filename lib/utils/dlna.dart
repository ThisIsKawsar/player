import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

/// A TV / speaker on the local network that can play a link (UPnP
/// MediaRenderer with an AVTransport service).
class DlnaDevice {
  final String name;
  final String model;
  final String location; // description URL, unique per device
  final Uri avTransport; // control URL

  const DlnaDevice({
    required this.name,
    required this.model,
    required this.location,
    required this.avTransport,
  });
}

/// Playback state reported by a renderer.
class DlnaStatus {
  final String state; // PLAYING, PAUSED_PLAYBACK, STOPPED, TRANSITIONING...
  final Duration position;
  final Duration duration;
  const DlnaStatus(this.state, this.position, this.duration);

  bool get isPlaying => state == 'PLAYING' || state == 'TRANSITIONING';
}

/// SSDP discovery and AVTransport control.
class Dlna {
  static const _avt = 'urn:schemas-upnp-org:service:AVTransport:1';
  static const _timeout = Duration(seconds: 6);

  /// Devices answering within [wait], reported as they're found.
  static Stream<DlnaDevice> discover({
    Duration wait = const Duration(seconds: 5),
  }) {
    final controller = StreamController<DlnaDevice>();
    final seen = <String>{};
    RawDatagramSocket? socket;
    Timer? stop;

    Future<void> describe(String location) async {
      try {
        final d = await _describe(location);
        if (d != null && !controller.isClosed) controller.add(d);
      } catch (_) {}
    }

    Future<void> start() async {
      try {
        var sent = false;
        Object? lastError;
        socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        socket!.broadcastEnabled = true;
        socket!.listen((event) {
          if (event != RawSocketEvent.read) return;
          final dg = socket?.receive();
          if (dg == null) return;
          final text = utf8.decode(dg.data, allowMalformed: true);
          final m = RegExp(
            r'^location:\s*(\S+)',
            caseSensitive: false,
            multiLine: true,
          ).firstMatch(text);
          final loc = m?.group(1);
          if (loc != null && seen.add(loc)) describe(loc);
        });
        for (final target in [
          _avt,
          'urn:schemas-upnp-org:device:MediaRenderer:1',
        ]) {
          final msg = utf8.encode(
            'M-SEARCH * HTTP/1.1\r\n'
            'HOST: 239.255.255.250:1900\r\n'
            'MAN: "ssdp:discover"\r\n'
            'MX: 2\r\n'
            'ST: $target\r\n\r\n',
          );
          for (var i = 0; i < 2; i++) {
            try {
              socket?.send(msg, InternetAddress('239.255.255.250'), 1900);
              sent = true;
            } catch (e) {
              lastError = e;
            }
          }
        }
        if (!sent) throw lastError ?? const SocketException('No network');
      } catch (e) {
        if (!controller.isClosed) controller.addError(e);
      }
      stop = Timer(wait, () async {
        socket?.close();
        // Give in-flight descriptions a moment.
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!controller.isClosed) await controller.close();
      });
    }

    controller.onListen = start;
    controller.onCancel = () {
      stop?.cancel();
      socket?.close();
    };
    return controller.stream;
  }

  static Future<DlnaDevice?> _describe(String location) async {
    final res = await http.get(Uri.parse(location)).timeout(_timeout);
    if (res.statusCode != 200) return null;
    final doc = XmlDocument.parse(utf8.decode(res.bodyBytes));
    String? text(XmlElement e, String tag) =>
        e.findAllElements(tag).firstOrNull?.innerText.trim();
    final root = doc.rootElement;
    final base = text(root, 'URLBase');
    final baseUri = Uri.parse(base?.isNotEmpty == true ? base! : location);
    for (final service in root.findAllElements('service')) {
      final type = text(service, 'serviceType') ?? '';
      if (!type.startsWith('urn:schemas-upnp-org:service:AVTransport:')) {
        continue;
      }
      final control = text(service, 'controlURL');
      if (control == null) continue;
      // The device element that owns this service.
      XmlElement? device = service.parentElement;
      while (device != null && device.name.local != 'device') {
        device = device.parentElement;
      }
      final d = device ?? root;
      return DlnaDevice(
        name: text(d, 'friendlyName') ?? Uri.parse(location).host,
        model: text(d, 'modelName') ?? '',
        location: location,
        avTransport: baseUri.resolve(control),
      );
    }
    return null;
  }

  static Future<XmlDocument> _soap(
    DlnaDevice d,
    String action,
    String args,
  ) async {
    final body =
        '<?xml version="1.0" encoding="utf-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body><u:$action xmlns:u="$_avt">'
        '<InstanceID>0</InstanceID>$args'
        '</u:$action></s:Body></s:Envelope>';
    final res = await http
        .post(
          d.avTransport,
          headers: {
            'Content-Type': 'text/xml; charset="utf-8"',
            'SOAPACTION': '"$_avt#$action"',
          },
          body: utf8.encode(body),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      final err = RegExp(
        r'<errorDescription>([^<]*)</errorDescription>',
      ).firstMatch(res.body)?.group(1);
      throw HttpException(err ?? 'The TV refused $action (${res.statusCode})');
    }
    return XmlDocument.parse(utf8.decode(res.bodyBytes));
  }

  static String _esc(String s) => const HtmlEscape().convert(s);

  /// Tells [d] to play [url] (starting at [start], if the TV can seek).
  static Future<void> play(
    DlnaDevice d,
    String url, {
    required String title,
    String mime = 'video/mp4',
    Duration start = Duration.zero,
  }) async {
    final didl =
        '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" '
        'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
        '<item id="0" parentID="-1" restricted="1">'
        '<dc:title>${_esc(title)}</dc:title>'
        '<upnp:class>object.item.videoItem</upnp:class>'
        '<res protocolInfo="http-get:*:$mime:*">${_esc(url)}</res>'
        '</item></DIDL-Lite>';
    try {
      await _soap(d, 'Stop', '');
    } catch (_) {}
    await _soap(
      d,
      'SetAVTransportURI',
      '<CurrentURI>${_esc(url)}</CurrentURI>'
          '<CurrentURIMetaData>${_esc(didl)}</CurrentURIMetaData>',
    );
    await _soap(d, 'Play', '<Speed>1</Speed>');
    if (start > const Duration(seconds: 5)) {
      // TVs accept seeks only once the media is loaded.
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        try {
          final s = await status(d);
          if (s.state == 'PLAYING') {
            await seek(d, start);
            break;
          }
        } catch (_) {}
      }
    }
  }

  static Future<void> resume(DlnaDevice d) =>
      _soap(d, 'Play', '<Speed>1</Speed>');
  static Future<void> pause(DlnaDevice d) => _soap(d, 'Pause', '');
  static Future<void> stop(DlnaDevice d) => _soap(d, 'Stop', '');

  static Future<void> seek(DlnaDevice d, Duration to) =>
      _soap(d, 'Seek', '<Unit>REL_TIME</Unit><Target>${_clock(to)}</Target>');

  static Future<DlnaStatus> status(DlnaDevice d) async {
    final info = await _soap(d, 'GetTransportInfo', '');
    final pos = await _soap(d, 'GetPositionInfo', '');
    String t(XmlDocument x, String tag) =>
        x.findAllElements(tag).firstOrNull?.innerText.trim() ?? '';
    return DlnaStatus(
      t(info, 'CurrentTransportState'),
      _parseClock(t(pos, 'RelTime')),
      _parseClock(t(pos, 'TrackDuration')),
    );
  }

  static String _clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  static Duration _parseClock(String s) {
    final parts = s.split('.').first.split(':');
    if (parts.length != 3) return Duration.zero;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    final sec = int.tryParse(parts[2]) ?? 0;
    return Duration(hours: h, minutes: m, seconds: sec);
  }
}
