"""Supertonic 3 text to speech, run locally with sherpa-onnx."""
import os,glob,numpy as np,sherpa_onnx as so
D=glob.glob('x_super/*')[0]+'/'; _t=None  # run from the models folder
def tts():
    global _t
    if _t is None:
        c=so.OfflineTtsSupertonicModelConfig(duration_predictor=D+'duration_predictor.int8.onnx',text_encoder=D+'text_encoder.int8.onnx',vector_estimator=D+'vector_estimator.int8.onnx',vocoder=D+'vocoder.int8.onnx',tts_json=D+'tts.json',unicode_indexer=D+'unicode_indexer.bin',voice_style=D+'voice.bin')
        _t=so.OfflineTts(so.OfflineTtsConfig(model=so.OfflineTtsModelConfig(supertonic=c,num_threads=1,provider='cpu')))
    return _t
def raw(sid,text,speed=1.0,steps=12):
    g=so.GenerationConfig(); g.sid=sid; g.speed=speed; g.num_steps=steps; g.extra={'lang':'pt'}
    a=tts().generate(text,g); return np.asarray(a.samples,np.float64),a.sample_rate
