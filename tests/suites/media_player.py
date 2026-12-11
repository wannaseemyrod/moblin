from array import array

from systest import wait_until
from systest_moblin.ffmpeg import ffmpeg_run

from ..utils.generate_device_settings import RECORD_STREAM_SETTINGS
from ..utils.generate_device_settings import CameraPosition
from ..utils.generate_device_settings import mic_id
from ..utils.generate_device_settings import uuid
from ..utils.moblin import Moblin
from ..utils.test_case import TestCase
from ..utils.utils import FILES_DIR

SAMPLE_RATE = 4000
CHANNELS = 2


class MediaPlayerPausedAudio(TestCase):
    """Record a paused Media Player mic and verify that it supplies silent audio."""

    def setup(self):
        path = FILES_DIR / "media-player.mp4"
        ffmpeg_run(
            "-f",
            "lavfi",
            "-i",
            "testsrc=size=160x90:rate=12",
            "-f",
            "lavfi",
            "-i",
            "sine=frequency=440:sample_rate=48000",
            "-t",
            "3",
            "-c:v",
            "libx264",
            "-pix_fmt",
            "yuv420p",
            "-c:a",
            "aac",
            str(path),
        )
        scene_id = uuid()
        player_id = uuid()
        file_id = uuid()
        self.moblin.import_settings(
            overrides={
                "streams": [RECORD_STREAM_SETTINGS],
                "scenes": [
                    {"name": "Idle", "enabled": True, "cameraPosition": CameraPosition.NONE},
                    {
                        "id": scene_id,
                        "name": "Paused media player",
                        "enabled": True,
                        "cameraPosition": CameraPosition.MEDIA_PLAYER,
                        "mediaPlayerCameraId": player_id,
                        "overrideMic": True,
                        "micId": mic_id(player_id),
                    },
                ],
                "mediaPlayers": {
                    "players": [
                        {
                            "id": player_id,
                            "name": "Test player",
                            "playlist": [{"id": file_id, "name": "Test clip"}],
                        }
                    ]
                },
            },
            files={f"Medias/{file_id}.mp4": path},
        )
        self.moblin.set_scene_id(scene_id)
        self.moblin.wait_for_scene(scene_id)
        wait_until(lambda: self.moblin.get_state().get("mic") == mic_id(player_id), "the Media Player mic")

    def run(self):
        input_path = self.moblin.record(6, f"{self.name}.mp4")
        pcm_path = FILES_DIR / "media-player.pcm"
        ffmpeg_run(
            "-i",
            str(input_path),
            "-map",
            "0:a:0",
            "-ac",
            str(CHANNELS),
            "-ar",
            str(SAMPLE_RATE),
            "-f",
            "s16le",
            str(pcm_path),
        )
        samples = array("h", pcm_path.read_bytes())
        self.assert_greater_equal(
            len(samples), 4 * SAMPLE_RATE * CHANNELS, "Audio samples recorded before Play."
        )
        self.assert_less_equal(max(map(abs, samples)), 1, "Peak audio sample while paused.")


def tests(moblin: Moblin):
    return [MediaPlayerPausedAudio(moblin)]
