const appBase = 'https://mysmartsolution.co.in/webs/nsrsvp/';
const buildNumber = 35;
final base = Uri.parse(appBase);
bool trusted(Uri? url) => url != null && url.scheme == 'https' && url.host == base.host && url.port == base.port && url.userInfo.isEmpty && (url.path == base.path.substring(0,base.path.length-1) || url.path.startsWith(base.path)) && !url.pathSegments.any((s)=>s=='.'||s=='..'||s.contains('/')||s.contains('\\'));
String? nativeAction(Uri? url, Uri? current) {
  if (url==null||current==null||!trusted(url)||!trusted(current)||!url.path.startsWith(base.path)) return null;
  final action=url.path.substring(base.path.length);
  final path=current.path.replaceFirst(RegExp(r'/+$'),'');
  if(action=='__native/contacts' && path== '${base.path}contacts') return 'contacts';
  if(action=='__native/qr' && RegExp(r'/rsvp/[0-9a-fA-F-]{36}/checkin$').hasMatch(path)) return 'qr';
  if(action=='__native/push' && path=='${base.path}notifications') return 'push';
  if(action=='__native/flow' && RegExp(r'/whatsapp/flows/[0-9a-fA-F-]{36}/design$').hasMatch(path)) return 'flow';
  return null;
}
