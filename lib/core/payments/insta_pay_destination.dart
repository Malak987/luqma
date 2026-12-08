import 'package:equatable/equatable.dart';

class InstaPayDestination extends Equatable {
  const InstaPayDestination._(this.link, this.recipient);

  final Uri link;
  final String recipient;

  static final _handle = RegExp(r'^[A-Za-z0-9._-]+$');
  static final _token = RegExp(r'^[A-Za-z0-9_-]+$');

  static InstaPayDestination? tryParse(String? value, {String? recipient}) {
    final uri = value == null ? null : Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.authority != 'ipn.eg' ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final segments = uri.pathSegments;
    if (segments.length != 4 ||
        segments.first != 'S' ||
        !_handle.hasMatch(segments[1]) ||
        segments[2] != 'instapay' ||
        !_token.hasMatch(segments[3])) {
      return null;
    }
    final account = '${segments[1].toLowerCase()}@instapay';
    if (recipient != null && recipient.trim().toLowerCase() != account) {
      return null;
    }
    return InstaPayDestination._(uri, account);
  }

  @override
  List<Object> get props => [link, recipient];
}
