import sys,os,importlib.util,wave,numpy as np
V='/tmp/claude-0/s/462489978673/scratchpad/voz'; O='/tmp/claude-0/s/462489978673/scratchpad/trailer/voz/'; os.makedirs(O,exist_ok=True)
sys.argv=['x',V]; sp=importlib.util.spec_from_file_location('v','/home/user/project-viewpoint/tank-coop/tools/voices.py'); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
L=[('r1','rad','Aqui é o Farol. Se ainda tem alguém vivo aí fora, responde.'),
('c1','cap','Somos quatro. Um tanque velho, e carvão pra uma noite.'),
('f1','fog','Fornalha acesa, capitão.'),
('c2','cap','Então anda, Beto.'),
('a1','ati','~Capitão. Tô escutando alguma coisa.'),
('c3','cap','~Desliga o motor.'),
('c4','cap','!Contato! Contato na frente!'),
('m1','mot','!Tão subindo no tanque!'),
('a2','ati','!Acertou o casco! Desgraçados!'),
('m2','mot','~Aquilo não é um prédio.'),
('a3','ati','!Fogo!'),
('a4','ati','!Eu acertei! Por que ele não caiu?'),
('c5','cap','!Carrega! Carrega de novo!'),
('r2','rad','Fornalha, sai daí! Sai daí agora!'),
('c6','cap','~Agora.'),
('m3','mot','Alguém viu meu café?'),
('f2','fog','Queimei.'),
('m4','mot','O café?'),
('f3','fog','A caneca.')]
for k,w,t in L:
    x=m.act(w,t); w_=wave.open(O+k+'.wav','wb'); w_.setnchannels(1); w_.setsampwidth(2); w_.setframerate(22050); w_.writeframes((x*32000).astype(np.int16).tobytes()); w_.close(); print(k,round(len(x)/22050,2),end='  ')
