"""Encodes a PNG frame sequence to H.264 (MP4, no audio) with Blender's bundled FFmpeg.

Usage:
    blender -b --factory-startup -P tools/welcome_render/encode_video.py -- <frames_dir> <out.mp4> <count>
Frames are named frame_0001.png ... and are already composited over the studio colour.
"""
import os
import sys

import bpy

argv = sys.argv[sys.argv.index('--') + 1:]
frames_dir, out, count = argv[0], argv[1], int(argv[2])
FPS = 60

sc = bpy.context.scene
files = sorted(f for f in os.listdir(frames_dir) if f.endswith('.png'))[:count]
img = bpy.data.images.load(os.path.join(frames_dir, files[0]))
w, h = img.size
bpy.data.images.remove(img)

sc.render.resolution_x, sc.render.resolution_y = w, h
sc.render.resolution_percentage = 100
sc.render.fps = FPS
sc.frame_start, sc.frame_end = 1, len(files)
sc.view_settings.view_transform = 'Standard'
sc.view_settings.look = 'None'
sc.sequencer_colorspace_settings.name = 'sRGB'

sed = sc.sequence_editor_create()
coll = sed.strips if hasattr(sed, 'strips') else sed.sequences
strip = coll.new_image(name='reveal', filepath=os.path.join(frames_dir, files[0]), channel=1, frame_start=1)
for f in files[1:]:
    strip.elements.append(f)
strip.colorspace_settings.name = 'sRGB'

ims = sc.render.image_settings
if hasattr(ims, 'media_type'):
    ims.media_type = 'VIDEO'
ims.file_format = 'FFMPEG'
ff = sc.render.ffmpeg
ff.format = 'MPEG4'
ff.codec = 'H264'
ff.constant_rate_factor = os.environ.get('MC_CRF', 'HIGH')  # HIGH = CRF 20
ff.ffmpeg_preset = 'BEST'
ff.gopsize = 30
ff.audio_codec = 'NONE'
sc.render.use_sequencer = True
sc.render.filepath = out
bpy.ops.render.render(animation=True)
# Blender appends the frame range to the name when the path has no extension handling; normalise.
d = os.path.dirname(out)
for f in os.listdir(d):
    if f.endswith('.mp4') and f != os.path.basename(out) and f.startswith(os.path.splitext(os.path.basename(out))[0]):
        os.replace(os.path.join(d, f), out)
print('ENCODED', out, os.path.getsize(out))
