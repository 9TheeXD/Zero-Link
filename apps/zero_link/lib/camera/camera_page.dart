import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zl_video/zl_video.dart';

import '../app_state.dart';
import '../checks_page.dart';
import '../l10n/l10n.dart';
import '../src/rust/api/camera.dart';
import '../src/rust/api/screen.dart' show ViewEnd;
import '../widgets.dart';
import 'cameras.dart';

final _onWindows = defaultTargetPlatform == TargetPlatform.windows;

/// Whether to use [phone], which offers itself, as the camera of this computer.
Future<void> askCamera(BuildContext context, AppState state, Peer phone) async {
  final l10n = L10n.of(context);
  final yes = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => FormKeys(
      child: AlertDialog(
        title: Text(l10n.cameraOffered(phone.name)),
        scrollable: true,
        content: Text(l10n.cameraOfferedHow),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            autofocus: byKeyboard,
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.cameraUse),
          ),
        ],
      ),
    ),
  );
  if (yes == true && context.mounted) CameraPage.open(context, state, phone);
}

/// On the page of a device: its camera for this computer, or the camera of this phone for it.
class CameraSection extends StatelessWidget {
  const CameraSection({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final mayUse = !state.isMobile && peer.allowed.camera;
    final mayBe =
        state.permissions.contains(Permission.camera) && usesCameras(peer);
    if (peer.status != PeerStatus.connected ||
        peer.minor < 3 ||
        !mayUse && !mayBe) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            onPressed: mayUse
                ? () => CameraPage.open(context, state, peer)
                : () => _offer(context, l10n),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(mayUse ? l10n.cameraOpen : l10n.cameraBe(peer.name)),
          ),
          if (mayBe && !peer.granted.camera) ...[
            const SizedBox(height: 6),
            Text(
              l10n.cameraBeHow(l10n.cameraTitle, peer.name),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _offer(BuildContext context, L10n l10n) async {
    final messenger = ScaffoldMessenger.of(context);
    var said = l10n.cameraAsked(peer.name);
    try {
      if (!peer.granted.camera) {
        await state.setPermission(peer, Permission.camera, true);
      }
      await offerCamera(fingerprint: peer.fingerprint);
    } catch (_) {
      said = l10n.cameraAskFailed(peer.name);
    }
    messenger.showSnackBar(SnackBar(content: Text(said)));
  }
}

/// Camera and microphone of a linked phone, which programs of this computer get. They go on when
/// this is closed.
class CameraPage extends StatefulWidget {
  const CameraPage({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  static void open(BuildContext context, AppState state, Peer peer) {
    state.cameras.use(peer);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CameraPage(state: state, peer: peer),
      ),
    );
  }

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  CameraOutlets? _outlets;

  Peer get _peer => widget.peer;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final outlets = await cameraOutlets();
    if (mounted) setState(() => _outlets = outlets);
  }

  @override
  Widget build(BuildContext context) => PanelPage(
    title: _peer.name,
    child: ListenableBuilder(
      listenable: widget.state.cameras,
      builder: (context, _) {
        final camera = widget.state.cameras.current;
        // Another phone took its place meanwhile, or it was stopped.
        return camera == null || camera.peer != _peer
            ? _Notice(
                L10n.of(context).cameraStopped(_peer.name),
                onRetry: () => widget.state.cameras.use(_peer),
              )
            : _content(context, camera);
      },
    ),
  );

  Widget _content(BuildContext context, PhoneCamera camera) {
    final l10n = L10n.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    if (camera.phase == CameraPhase.ended) return _ended(l10n, camera);
    final outlets = _outlets;
    final missing =
        outlets != null &&
        (!outlets.camera ||
            !outlets.microphone ||
            !_onWindows && !outlets.loopback);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _picture(context, l10n, camera),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (camera.hasBoth)
              IconButton.filledTonal(
                tooltip: l10n.cameraFlip,
                onPressed: camera.camera
                    ? () => camera.set(front: !camera.front)
                    : null,
                icon: const Icon(Icons.cameraswitch_outlined),
              ),
            IconButton.filledTonal(
              tooltip: l10n.cameraTurn,
              onPressed: camera.camera
                  ? () => camera.set(turns: (camera.turns + 1) % 4)
                  : null,
              icon: const Icon(Icons.rotate_right),
            ),
            if (camera.hasTorch)
              IconButton.filledTonal(
                tooltip: l10n.cameraTorch,
                isSelected: camera.torch,
                onPressed: camera.camera
                    ? () => camera.set(torch: !camera.torch)
                    : null,
                icon: const Icon(Icons.flashlight_off_outlined),
                selectedIcon: const Icon(Icons.flashlight_on),
              ),
          ],
        ),
        _switch(
          l10n.cameraSwitch,
          l10n.cameraChoose('Zero Link'),
          camera.camera,
          camera.cameraError,
          (on) => camera.set(camera: on),
        ),
        _switch(
          l10n.microphoneSwitch,
          l10n.cameraChoose(_onWindows ? 'CABLE Output' : 'Zero Link'),
          camera.microphone,
          camera.microphoneError,
          (on) => camera.set(microphone: on),
        ),
        const SizedBox(height: 16),
        Choice<bool>(
          label: l10n.cameraSize,
          value: camera.large,
          options: const {false: '720p', true: '1080p'},
          onChanged: (large) => camera.set(large: large),
        ),
        if (missing) ...[
          const SizedBox(height: 20),
          Text(l10n.cameraNeeds, style: small),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChecksPage(state: widget.state),
                  ),
                );
                await _look();
              },
              child: Text(l10n.checkDevice),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.tonal(
          onPressed: () {
            Navigator.of(context).pop();
            widget.state.cameras.close();
          },
          child: Text(l10n.cameraStop),
        ),
        const SizedBox(height: 8),
        Text(l10n.cameraGoesOn, style: small),
      ],
    );
  }

  Widget _picture(BuildContext context, L10n l10n, PhoneCamera camera) {
    final colors = Theme.of(context).colorScheme;
    final size = camera.size;
    final waiting =
        camera.phase != CameraPhase.off && (camera.camera && size == null);
    final said = switch (camera.phase) {
      CameraPhase.lost => l10n.screenLost(_peer.name),
      _ when waiting && camera.overdue => l10n.cameraLate(_peer.name),
      _ when waiting => l10n.cameraWaiting(_peer.name),
      _ when !camera.camera => l10n.cameraOff,
      _ => null,
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 160),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: said == null
          ? AspectRatio(
              aspectRatio: 16 / 9,
              child: ColoredBox(
                color: Colors.black,
                child: VideoView(texture: camera.texture!, size: size!),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (waiting)
                      const SizedBox.square(
                        dimension: 28,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      )
                    else
                      Icon(
                        Icons.videocam_off_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                    const SizedBox(height: 12),
                    Text(said, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _switch(
    String title,
    String how,
    bool on,
    String? error,
    ValueChanged<bool> onChanged,
  ) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final failed = on && error != null && error.isNotEmpty;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: theme.textTheme.titleSmall),
      subtitle: on
          ? Text(
              failed ? l10n.cameraNoOutlet(error) : how,
              style: theme.textTheme.bodySmall?.copyWith(
                color: failed ? theme.colorScheme.error : null,
              ),
            )
          : null,
      value: on,
      onChanged: onChanged,
    );
  }

  Widget _ended(L10n l10n, PhoneCamera camera) {
    final name = _peer.name;
    final (title, how) = switch (camera.end!) {
      ViewEnd.notAllowed => (
        l10n.cameraNotAllowed(name),
        l10n.cameraAllowHow(name, l10n.cameraTitle),
      ),
      ViewEnd.busy => (l10n.cameraBusy(name), null),
      ViewEnd.notInFront => (l10n.cameraNotInFront(name), null),
      ViewEnd.stopped => (l10n.cameraStopped(name), null),
      ViewEnd.linkLost => (l10n.screenLost(name), null),
      ViewEnd.unsupported || ViewEnd.failed => (
        l10n.cameraFailed(name),
        camera.detail.isEmpty ? null : cameraFailure(l10n, camera.detail),
      ),
    };
    return _Notice(title, how: how, onRetry: camera.open);
  }
}

/// What the phone says, in the language of the one who reads it.
String cameraFailure(L10n l10n, String detail) => switch (detail) {
  'only an app in full screen gets the camera' => l10n.cameraFullScreen,
  'another app uses the camera' => l10n.cameraTaken,
  'the device is too hot for its camera' => l10n.cameraHot,
  'the app may not use the camera' => l10n.cameraRefused,
  'the camera gives no pictures' => l10n.cameraSilent,
  _ => detail,
};

class _Notice extends StatelessWidget {
  const _Notice(this.title, {this.how, required this.onRetry});

  final String title;
  final String? how;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(liveRegion: true, child: Text(title, style: text.titleLarge)),
        if (how case final how?) ...[
          const SizedBox(height: 8),
          SelectableText(how, style: text.bodyLarge),
        ],
        const SizedBox(height: 20),
        FilledButton(
          autofocus: byKeyboard,
          onPressed: onRetry,
          child: Text(L10n.of(context).tryAgain),
        ),
      ],
    );
  }
}
