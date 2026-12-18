import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../services/activation_service.dart';
import '../services/content_source.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

class AddPlaylistScreen extends StatefulWidget {
  const AddPlaylistScreen({super.key, this.canPop = true});
  final bool canPop;

  @override
  State<AddPlaylistScreen> createState() => _AddPlaylistScreenState();
}

class _AddPlaylistScreenState extends State<AddPlaylistScreen> {
  final _xName = TextEditingController();
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _mName = TextEditingController();
  final _m3u = TextEditingController();
  final _aPhone = TextEditingController();
  final _aCode = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    for (final c in [_xName, _server, _user, _pass, _mName, _m3u, _aPhone, _aCode]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _activate() async {
    FocusScope.of(context).unfocus();
    final phone = _aPhone.text.trim();
    final code = _aCode.text.trim();
    if (phone.length < 10 || code.isEmpty) {
      _snack('اكتب رقم الموبايل وكود التفعيل اللي وصلك من $kStoreName');
      return;
    }
    setState(() => _busy = true);
    try {
      final s = context.read<AppState>();
      final r = await ActivationService.activate(phone: phone, code: code, deviceId: s.deviceId);
      final p = Playlist(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: r.name.isEmpty ? 'اشتراك نوفا سات' : 'نوفا سات • ${r.name}',
        type: PlaylistType.xtream,
        server: r.server,
        username: r.username,
        password: r.password,
        phone: phone,
        code: code,
      );
      await s.addPlaylist(p);
      if (!mounted) return;
      if (widget.canPop) Navigator.of(context).pop();
    } on ActivationNetworkException {
      if (mounted) _snack('تأكد من اتصال الإنترنت وحاول مرة أخرى');
    } catch (e) {
      if (mounted) _snack(errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit(PlaylistType type) async {
    FocusScope.of(context).unfocus();
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final Playlist p;
    if (type == PlaylistType.xtream) {
      if (_server.text.trim().isEmpty || _user.text.trim().isEmpty || _pass.text.trim().isEmpty) {
        _snack('من فضلك اكتب رابط السيرفر واسم المستخدم وكلمة المرور');
        return;
      }
      p = Playlist(
        id: id,
        name: _xName.text.trim().isEmpty ? 'اشتراكي' : _xName.text.trim(),
        type: type,
        server: _server.text.trim(),
        username: _user.text.trim(),
        password: _pass.text.trim(),
      );
    } else {
      if (_m3u.text.trim().isEmpty) {
        _snack('من فضلك اكتب رابط قائمة M3U');
        return;
      }
      p = Playlist(
        id: id,
        name: _mName.text.trim().isEmpty ? 'قائمة M3U' : _mName.text.trim(),
        type: type,
        m3uUrl: _m3u.text.trim(),
      );
    }

    setState(() => _busy = true);
    try {
      final src = ContentSource.create(p);
      if (type == PlaylistType.xtream) {
        final acc = await src.accountInfo();
        final exp = acc?.expDate;
        if (exp != null && exp.isBefore(DateTime.now())) {
          throw SourceException('الاشتراك منتهي منذ ${fmtDate(exp)}، جدد الاشتراك ثم حاول مرة أخرى');
        }
      } else {
        await src.categories(ContentType.live);
      }
      if (!mounted) return;
      await context.read<AppState>().addPlaylist(p);
      if (!mounted) return;
      if (widget.canPop) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) _snack(errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final act = ActivationService.enabled;
    return DefaultTabController(
      length: act ? 3 : 2,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: widget.canPop,
          title: Text(widget.canPop ? 'إضافة اشتراك' : 'أهلاً بك في $kAppName'),
          bottom: TabBar(
            isScrollable: act,
            tabs: [
              if (act) const Tab(icon: Icon(Icons.verified_user_outlined), text: 'تفعيل نوفا سات'),
              const Tab(icon: Icon(Icons.dns_outlined), text: 'Xtream Codes'),
              const Tab(icon: Icon(Icons.link), text: 'رابط M3U'),
            ],
          ),
        ),
        body: AbsorbPointer(
          absorbing: _busy,
          child: TabBarView(
            children: [
              if (act)
                _form([
                  const _Hint('اكتب رقم موبايلك وكود التفعيل اللي وصلك من نوفا سات'),
                  TextField(
                    controller: _aPhone,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: inputDeco('رقم الموبايل', hint: '01xxxxxxxxx', icon: Icons.phone_android),
                  ),
                  TextField(
                    controller: _aCode,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _activate(),
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    maxLength: 12,
                    decoration: inputDeco('كود التفعيل', icon: Icons.key_rounded),
                  ),
                  _submitButton(_activate),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse('https://wa.me/$kStoreWhatsApp'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.chat),
                      label: const Text('مش معاك كود؟ اشترك عبر واتساب'),
                    ),
                  ),
                ]),
              _form([
                const _Hint('اكتب بيانات الاشتراك كما وصلتك من مزود الخدمة'),
                TextField(
                  controller: _xName,
                  textInputAction: TextInputAction.next,
                  decoration: inputDeco('اسم الاشتراك (اختياري)', icon: Icons.label_outline),
                ),
                TextField(
                  controller: _server,
                  textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  decoration: inputDeco('رابط السيرفر',
                      hint: 'http://example.com:8080', icon: Icons.dns_outlined),
                ),
                TextField(
                  controller: _user,
                  textInputAction: TextInputAction.next,
                  textDirection: TextDirection.ltr,
                  decoration: inputDeco('اسم المستخدم', icon: Icons.person_outline),
                ),
                TextField(
                  controller: _pass,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(PlaylistType.xtream),
                  obscureText: _obscure,
                  textDirection: TextDirection.ltr,
                  decoration: inputDeco(
                    'كلمة المرور',
                    icon: Icons.lock_outline,
                    suffix: IconButton(
                      icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                _submitButton(() => _submit(PlaylistType.xtream)),
              ]),
              _form([
                const _Hint('الصق رابط قائمة التشغيل (m3u / m3u8)'),
                TextField(
                  controller: _mName,
                  textInputAction: TextInputAction.next,
                  decoration: inputDeco('اسم القائمة (اختياري)', icon: Icons.label_outline),
                ),
                TextField(
                  controller: _m3u,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(PlaylistType.m3u),
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  maxLines: 3,
                  minLines: 1,
                  decoration: inputDeco('رابط M3U',
                      hint: 'http://example.com/get.php?username=...&type=m3u_plus',
                      icon: Icons.link),
                ),
                _submitButton(() => _submit(PlaylistType.m3u)),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(List<Widget> children) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (!widget.canPop) ...[
                Center(child: Image.asset('assets/icon.png', width: 72, height: 72)),
                const SizedBox(height: 8),
                const Center(child: BrandLine()),
                const SizedBox(height: 20),
              ],
              for (final w in children) Padding(padding: const EdgeInsets.only(bottom: 14), child: w),
            ],
          ),
        ),
      );

  Widget _submitButton(VoidCallback onPressed) => SizedBox(
        height: 50,
        child: FilledButton.icon(
          onPressed: _busy ? null : onPressed,
          icon: _busy
              ? const SizedBox(
                  width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.login),
          label: Text(_busy ? 'جاري التحقق...' : 'دخول'),
        ),
      );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(color: Colors.white60), textAlign: TextAlign.center);
}
