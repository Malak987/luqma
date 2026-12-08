import 'package:equatable/equatable.dart';

class InstaPayDestination extends Equatable {
  const InstaPayDestination._(this.link, this.recipient, this.recipientName);

  final Uri? link;
  final String recipient;
  final String? recipientName;

  static final _handle = RegExp(r'^[A-Za-z0-9._-]+$');
  static final _token = RegExp(r'^[A-Za-z0-9_-]+$');
  static final _ipa = RegExp(r'^[a-z0-9._-]+@instapay$');
  static final _mobile = RegExp(r'^(?:0|\+20|0020)(1[0125][0-9]{8})$');

  static InstaPayDestination? tryParse(
    String? value, {
    String? recipient,
    String? recipientName,
  }) {
    final requestedRecipient = _normalizeRecipient(recipient);
    final trimmedName = recipientName?.trim();
    final nameAsIpa = trimmedName?.toLowerCase();
    final usesIpaForName = nameAsIpa?.endsWith('@instapay') == true;
    final configuredIpa = usesIpaForName ? _normalizeRecipient(nameAsIpa) : null;
    if ((usesIpaForName && configuredIpa == null) ||
        (configuredIpa != null &&
            requestedRecipient?.contains('@') == true &&
            requestedRecipient != configuredIpa)) {
      return null;
    }
    final name = usesIpaForName || trimmedName == null || trimmedName.isEmpty
        ? null
        : trimmedName;
    final url = value?.trim() ?? '';
    if (url.isEmpty) {
      final account = requestedRecipient ?? configuredIpa;
      return account == null ? null : InstaPayDestination._(null, account, name);
    }
    final uri = Uri.tryParse(url);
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
    if ((recipient?.contains('@') == true && requestedRecipient != account) ||
        (configuredIpa != null && configuredIpa != account)) {
      return null;
    }
    return InstaPayDestination._(uri, account, name);
  }

  static String? _normalizeRecipient(String? value) {
    final account = value?.trim().toLowerCase();
    if (account == null) return null;
    if (_ipa.hasMatch(account)) return account;
    final number = _mobile.firstMatch(account.replaceAll(RegExp(r'[\s-]'), ''));
    return number == null ? null : '0${number[1]}';
  }

  bool matchesTransfer(InstaPayDestination other) =>
      link == other.link && recipient == other.recipient;

  @override
  List<Object?> get props => [link, recipient, recipientName];
}
