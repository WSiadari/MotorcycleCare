"""Decodes frames of a video to PNG with Blender's bundled FFmpeg (07_verify.py and screen-recording QA).

Usage:
    blender -b --factory-startup -P tools/welcome_render/decode_frame.py -- <video> <frame> <out.png>
    blender -b --factory-startup -P tools/welcome_render/decode_frame.py -- <video> every:<step> <out_dir>
"""
import os
import sys

import bpy

argv = sys.argv[sys.argv.index('--') + 1:]
video, which, out = argv[0], argv[1], argv[2]

sc = bpy.context.scene
sc.view_settings.view_transform = 'Standard'
sc.view_settings.look = 'None'
sc.sequencer_colorspace_settings.name = 'sRGB'
sed = sc.sequence_editor_create()
coll = sed.strips if hasattr(sed, 'strips') else sed.sequences
strip = coll.new_movie(name='v', filepath=video, channel=1, frame_start=1)
strip.colorspace_settings.name = 'sRGB'
el = strip.elements[0] if hasattr(strip, 'elements') and len(strip.elements) else None
sc.render.resolution_x = el.orig_width if el else 1080
sc.render.resolution_y = el.orig_height if el else 668
sc.render.resolution_percentage = 100
sc.render.use_sequencer = True
ims = sc.render.image_settings
if hasattr(ims, 'media_type'):
    ims.media_type = 'IMAGE'
ims.file_format = 'PNG'
ims.color_mode = 'RGB'
if which.startswith('every:'):
    os.makedirs(out, exist_ok=True)
    sc.render.fps = round(strip.fps) if hasattr(strip, 'fps') else 30
    sc.frame_start, sc.frame_end = 1, strip.frame_final_duration
    sc.frame_step = int(which.split(':')[1])
    sc.render.filepath = os.path.join(out, 'f_')
    bpy.ops.render.render(animation=True)
    print('DECODED', strip.frame_final_duration, 'frames, step', sc.frame_step, 'fps', sc.render.fps, '->', out)
else:
    frame = int(which)
    sc.frame_start = sc.frame_end = frame
    sc.frame_set(frame)
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print('DECODED', video, frame, '->', out, 'of', strip.frame_final_duration)
