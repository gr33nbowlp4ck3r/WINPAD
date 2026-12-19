import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/remote_client.dart';

class MediaTab extends StatelessWidget {
  const MediaTab({super.key, required this.client});
  final RemoteClient client;

  @override
  Widget build(BuildContext context) {
    final pct = (client.volume * 100).round();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          client.muted ? Icons.volume_off : Icons.volume_up,
                          color: client.muted
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFF38BDF8),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Windows Volume',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    Text(
                      client.muted ? 'Muted' : '$pct%',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Slider(
                  value: client.muted ? 0 : client.volume,
                  min: 0,
                  max: 1,
                  onChanged: (v) => client.setVolume(v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          client.setVolume(client.volume - 0.05);
                        },
                        child: const Icon(Icons.remove),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: FilledButton.tonal(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          client.toggleMute();
                        },
                        child: Text(client.muted ? 'Unmute' : 'Mute'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          client.setVolume(client.volume + 0.05);
                        },
                        child: const Icon(Icons.add),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 64,
                child: FilledButton.tonal(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    client.sendMedia('prev');
                  },
                  child: const Icon(Icons.skip_previous, size: 28),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 64,
                child: FilledButton(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    client.sendMedia('play_pause');
                  },
                  child: const Icon(Icons.play_arrow, size: 32),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 64,
                child: FilledButton.tonal(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    client.sendMedia('next');
                  },
                  child: const Icon(Icons.skip_next, size: 28),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 64,
                child: FilledButton.tonal(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    client.sendMedia('stop');
                  },
                  child: const Icon(Icons.stop, size: 26),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.brightness_6_outlined, color: Color(0xFF9AA5B4)),
                        SizedBox(width: 8),
                        Text(
                          'Display Brightness',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    Text(client.brightness == null ? 'N/A' : '${client.brightness}%'),
                  ],
                ),
                const SizedBox(height: 8),
                if (client.brightness == null)
                  const Text(
                    'Brightness control is unavailable on this monitor (external displays require DDC/CI).',
                    style: TextStyle(fontSize: 12, color: Color(0xFF8A96A8)),
                  )
                else
                  Slider(
                    value: client.brightness!.toDouble().clamp(5, 100),
                    min: 5,
                    max: 100,
                    onChanged: (v) => client.setBrightness(v.round()),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
