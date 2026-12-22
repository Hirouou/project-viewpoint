"""The campaign script. Run to write story/story.json (read by game and voice tool).

Speakers: cap Capitao Amaro, mot Beto (motorista), ati Caio (atirador),
fog Ana (foguista), rad Farol (radio do Comando).  "!" shouts, "~" whispers.

Steps run in order:
 obj text | say lines (queued) | talk lines (waits) | go ix jz | pack n | near n
 gun ix jz | giant ix jz | clear | hold secs intensity text | wait s
 listen s (engine must be quiet) | save | amb 0..1 | supply | look name | toll
"""
import json, os

BARKS = {
 "front": [("ati","!Contato à frente!"),("mot","!Na nossa frente! Na nossa frente!"),("cap","!Inimigo à frente! Atirador, é seu!"),("ati","!Tô vendo os desgraçados, bem na frente!")],
 "left": [("mot","!Esquerda! Tão vindo pela esquerda!"),("cap","!Contato à esquerda! Gira essa torre!"),("fog","!Tem coisa correndo do lado esquerdo!")],
 "right": [("mot","!Direita! Olha a direita!"),("cap","!Contato à direita! Vira, vira!"),("fog","!Eles tão no lado direito!")],
 "rear": [("cap","!Atrás de nós! Cuidado com a retaguarda!"),("fog","!Tão vindo por trás! Atrás!"),("mot","!Na traseira! Eles deram a volta!")],
 "hull": [("mot","!Acertaram o casco! Aqueles desgraçados!"),("fog","!Pancada no casco! Tá entrando fumaça!"),("ati","!Que porrada! Todo mundo inteiro?"),("cap","!Impacto! Situação, rápido!"),("mot","!Eles furaram a gente! Eles furaram a gente!")],
 "cling": [("fog","!Tem bicho no casco! Tem bicho em cima!"),("mot","!Subiram na gente! Vou sacudir!"),("ati","!Tão arranhando a torre! Tira isso daqui!"),("cap","!Subiram no tanque! Beto, gira, gira!")],
 "shake": [("mot","!Caiu! Cai fora, bicho feio!"),("fog","!Isso, Beto! Soltaram!"),("cap","!Boa! Continua andando!")],
 "kill": [("ati","!Menos um!"),("ati","!Peguei! Peguei esse!"),("cap","!Esse já era!"),("ati","!Engole essa, sucata!"),("mot","!Boa, Caio! Mais um!"),("fog","!Isso! Acaba com eles!")],
 "mgkill": [("cap","!Derrubei!"),("cap","!Menos um na metralhadora!"),("mot","!Boa, capitão!"),("cap","!Vem, vem mais perto!")],
 "miss": [("ati","!Errei! Merda!"),("cap","!Passou longe! Corrige!"),("ati","!Não pegou! Carrega outra!")],
 "loaded": [("fog","!Carregado!"),("fog","!Pronto, atira!"),("fog","!Tá na agulha, vai!"),("fog","!Fechado! Manda ver!")],
 "fire": [("ati","!Fogo!"),("ati","!Atirando!"),("ati","!Vai, desgraça!")],
 "mgjam": [("cap","!A metralhadora travou! Tá fervendo!"),("cap","!Esquentou demais, segura aí!")],
 "belt": [("cap","!Fita nova! Voltei!"),("cap","!Metralhadora carregada!")],
 "press": [("fog","!Pressão caindo! Eu preciso de carvão nisso!"),("mot","!Tá sem força, Ana! Bota lenha nessa fornalha!"),("fog","!A caldeira tá morrendo, me dá um segundo!")],
 "leak": [("fog","!Vazamento! Tem vapor escapando!"),("mot","!Cuidado com o vapor! Fecha essa válvula!"),("fog","!Estourou um cano! Eu cuido, eu cuido!")],
 "sapper": [("cap","!Homem-bomba! Não deixa ele encostar!"),("ati","!O de barril vermelho! Mata esse primeiro!"),("mot","!Bomba! Tem um com bomba! Atira nele!")],
 "howl": [("fog","~Escutou isso? Ele tá chamando os outros."),("cap","!Uivador! Calem a boca desse bicho!"),("mot","!Ele tá chamando reforço! Que maravilha!")],
 "toll": [("mot","~O sino... Capitão, é o sino."),("cap","!Sineiro! Sineiro na área!"),("ati","!Lá vem o grandão!")],
 "charge": [("cap","!O olho tá vermelho! Vai atirar! Sai da frente!"),("mot","!Ele tá mirando! Ele tá mirando na gente!"),("ati","!Ele vai soltar o raio! Atira no olho!")],
 "beam": [("fog","!Tá queimando! O casco tá derretendo!"),("mot","!Tira a gente daqui! Tá pegando fogo!"),("cap","!Atrás do prédio! Agora! Agora!")],
 "eye": [("ati","!No olho! Bem no olho!"),("cap","!Isso! Ele sentiu! Mais uma!"),("ati","!Cambaleou! Me dá outra, Ana!")],
 "giantdown": [("mot","!Caiu! O desgraçado caiu!"),("cap","!Sineiro abatido! Bom tiro, Caio!"),("fog","!Ele tá no chão! Ele tá no chão!")],
 "gun": [("cap","!Canhão inimigo! Sai da linha de tiro!"),("ati","!Tem um canhão no entulho! Vou nele!"),("mot","!Tão atirando na gente! De onde veio isso?")],
 "gundown": [("ati","!Canhão destruído!"),("cap","!Calou a boca. Bom trabalho."),("mot","!Um canhão a menos!")],
 "low": [("fog","!O casco não aguenta mais uma dessa!"),("mot","!A gente vai morrer aqui dentro! Faz alguma coisa!"),("cap","!Recua e se protege! O casco tá no limite!")],
 "clear": [("cap","Limpo. Todo mundo inteiro?"),("ati","Acabou? Acabou. Acho que acabou."),("mot","Ufa. Achei que era hoje."),("fog","Respirem. Eu vou remendar o casco."),("cap","Setor limpo. Bom trabalho, pessoal.")],
 "stuck": [("mot","!Bati! Bati em alguma coisa!"),("cap","!Beto, olha por onde anda!"),("mot","!Tá preso! Vou dar ré!")],
 "squish": [("mot","!Passei por cima! Que nojo!"),("mot","!Esse virou tapete!")],
 "retreat": [("ati","!Isso, corre! Corre, covarde!"),("cap","!Tão recuando. Não baixem a guarda, eles voltam.")],
 "orders": [("cap","!Beto, segue em frente!"),("cap","!Beto, para o tanque!"),("cap","!Beto, dá ré!")],
 "idle": [("mot","Quieto demais. Eu não gosto disso."),("ati","Tô com o dedo coçando aqui."),("fog","Alguém mais tá ouvindo a caldeira chorar?"),("cap","Olhos abertos. Janela, telhado, esquina."),("mot","Capitão, tô escutando alguma coisa... Não, é o motor. Deixa."),("ati","Juro que aquela janela mexeu.")],
}

CHATS = [
 [("mot","Ei, Ana. Quando isso acabar, qual é a primeira coisa que você vai fazer?"),("fog","Banho. Água quente. Uma semana inteira."),("ati","Você mexe com água quente o dia todo."),("fog","Não é a mesma coisa, Caio.")],
 [("ati","Alguém pegou meu pão?"),("mot","Que pão?"),("ati","O pão que tava aqui, Beto. Do lado do extintor."),("mot","Achei que era do exército."),("ati","Desgraçado.")],
 [("fog","Capitão, por que o tanque chama Fornalha?"),("cap","Porque o primeiro nome não cabia na lateral."),("fog","E qual era?"),("cap","Caixão com Rodas.")],
 [("mot","Minha mãe queria que eu fosse padre."),("ati","Padre? Você?"),("mot","Ia ser melhor. Pelo menos o sino ficava parado.")],
 [("ati","Quantos a gente já derrubou?"),("cap","Eu parei de contar no inverno passado."),("ati","Eu não. Contei todos."),("cap","E ajuda a dormir?"),("ati","Não, senhor.")],
 [("fog","Tem carvão pra mais dois dias. Três, se o Beto parar de acelerar à toa."),("mot","Eu acelero porque tem monstro, Ana."),("fog","Tem monstro todo dia, Beto.")],
 [("mot","Vocês acham que eles sentem alguma coisa? Os bichos?"),("cap","Sentem fome."),("ati","E sentem quando eu acerto.")],
 [("fog","Tá nevando de novo."),("mot","Isso não é neve, Ana. É cinza."),("fog","Deixa eu achar que é neve.")],
 [("ati","Capitão, o senhor morava por aqui, não morava?"),("cap","Duas ruas pra direita. Prédio de janela verde."),("ati","Quer passar lá?"),("cap","Não tem mais prédio, Caio. Segue em frente.")],
 [("mot","Se eu morrer, meu cobertor fica pra Ana."),("ati","E pra mim?"),("mot","Pra você fica a conta do bar.")],
 [("fog","Sabe o que eu sinto falta? Silêncio. Silêncio bom."),("cap","Tem dois tipos de silêncio agora."),("fog","Pois é. E esse aqui é o outro.")],
 [("ati","Meu ouvido tá apitando desde terça."),("mot","O quê?"),("ati","Meu ouvido, tá apitando."),("mot","O quê?"),("ati","Vai se ferrar, Beto.")],
]

def go(x,z): return ["go",x,z]
def say(*l): return ["say"]+[list(a) for a in l]
def talk(*l): return ["talk"]+[list(a) for a in l]
def obj(t): return ["obj",t]
def pack(n): return ["pack",n]
def near(n): return ["near",n]
def gun(x,z): return ["gun",x,z]
def giant(x,z): return ["giant",x,z]
def hold(s,i,t): return ["hold",s,i,t]
def wait(s): return ["wait",s]
def listen(s): return ["listen",s]
def amb(i): return ["amb",i]
clear=["clear"]; save=["save"]; supply=["supply"]; toll=["toll"]

M = []

M.append({"title":"Fogo Baixo","place":"Distrito Sul, 05h40","seed":7,"look":"dawn",
 "brief":"Levar a Fornalha até a Praça do Relógio e abrir caminho para o comboio.",
 "cut":[
  ["street",("cap","Faz quarenta dias que os sinos começaram a andar.")],
  ["giant",("cap","Primeiro caiu o porto. Depois, a cidade inteira.")],
  ["creatures",("cap","O que sobrou de nós cabe num trem. E o trem sai da Estação Norte.")],
  ["tank",("cap","Entre eles e o trem só tem uma coisa que ainda funciona.")],
  ["crew",("fog","Pressão subindo. Bom dia, Fornalha."),("mot","Bom dia nada. São cinco da manhã.")],
  ["crew",("cap","Todo mundo no posto. Beto, tira a gente daqui.")]],
 "steps":[
  obj("Siga para o norte pela avenida"),
  say(("rad","Fornalha, aqui é o Farol. Escuta bem, porque eu só falo uma vez."),("rad","Sigam para o norte até a Praça do Relógio. O comboio passa por lá em uma hora."),("cap","Entendido, Farol. Fornalha em movimento."),("mot","Só falo uma vez, ele diz. Fala toda hora.")),
  go(0,-2),
  say(("cap","Ana, pressão."),("fog","Oitenta por cento. Ela acordou de mau humor, mas acordou."),("cap","Caio, testa a torre."),("ati","Girando. Range, mas gira.")),
  go(-2,-3), save,
  talk(("mot","Capitão... Tô escutando alguma coisa."),("cap","Para o tanque. Todo mundo quieto.")),
  obj("Pare o tanque e escute"), listen(6),
  talk(("fog","~É metal. Metal arrastando."),("ati","~Vem de trás daquele prédio."),("cap","~Esperem. Esperem...")),
  near(3), say(("cap","!Contato! Contato! Abram fogo!")), obj("Elimine as criaturas"), clear, save,
  say(("ati","Só isso? Três sucateiros?"),("cap","Três que a gente viu. Beto, anda."),("rad","Fornalha, ouvi tiros. Situação."),("cap","Três sucateiros. Resolvido."),("rad","Tem mais deles na Rua das Oficinas. Limpem no caminho.")),
  obj("Vá até a Rua das Oficinas"), go(-3,-5), go(-1,-6), pack(4),
  talk(("mot","Rua das Oficinas. Meu tio tinha uma loja aqui."),("ati","Vendia o quê?"),("mot","Bicicleta."),("ati","!Beto, bicicleta não tem pata! Olha ali!")),
  obj("Limpe a Rua das Oficinas"), clear, save,
  say(("fog","Remendei o que deu. O casco tá feio, mas tá fechado."),("cap","Feio serve.")),
  obj("Avance para a Praça do Relógio"), go(1,-7), supply, amb(.25), go(2,-9),
  say(("rad","Farol para Fornalha. Tem um canhão deles cobrindo a avenida. Montado em cima de um monte de entulho."),("ati","Eles têm canhão agora?"),("rad","Eles têm os nossos canhões agora."),("cap","Perfurante no tubo. Vamos calar isso.")),
  gun(1,-11), obj("Destrua o canhão na avenida"), clear, save,
  say(("rad","Boa. A praça fica logo adiante."),("mot","Logo adiante é onde sempre dá errado.")),
  obj("Chegue à Praça do Relógio"), amb(.2), go(-1,-11), go(-1,-13), amb(0),
  talk(("cap","Chegamos. Praça do Relógio."),("fog","Cadê o comboio?"),("cap","Atrasado. A gente segura a praça até ele passar.")),
  hold(150,.6,"Segure a Praça do Relógio"),
  save, obj("Ligue o relógio da praça"),
  talk(("rad","Fornalha, um favor. O gerador da praça alimenta a sirene do bairro. Se ela tocar, eles correm pra lá e não pra vocês."),("mot","E alguém tem que ir lá ligar."),("rad","Alguém com blindagem, de preferência.")),
  amb(.3), go(-3,-12), pack(4), say(("fog","!O gerador tá cheio deles! Tá quentinho, eles gostam!")), clear, save,
  talk(("fog","Ligando. Tapem os ouvidos."),("ati","Eu já não escuto nada mesmo.")),
  hold(100,.7,"Proteja o gerador"), go(-1,-13), save,
  talk(("rad","Fornalha, o comboio desviou. Repito, o comboio desviou."),("cap","Desviou pra onde, Farol?"),("rad","Perdemos o sinal deles perto da fábrica."),("mot","Maravilha. A gente segurou uma praça vazia."),("cap","Então a gente vai atrás deles.")),
  obj("Siga até a saída norte"), pack(5), say(("cap","!Emboscada! Eles tavam esperando a gente relaxar!")), clear,
  go(0,-15),
  talk(("fog","~Capitão. Escuta."),("mot","~É um sino."),("ati","~Não tem mais igreja nessa parte da cidade."),("cap","~Eu sei.")), toll, wait(5)]})

M.append({"title":"Bateria","place":"Bairro da Fábrica, 11h15","seed":21,"look":"grey",
 "brief":"Destruir a bateria de canhões que fechou o caminho do comboio.",
 "cut":[
  ["crew",("rad","Fornalha, achamos o motivo do desvio. Quatro canhões fecharam o bairro da fábrica.")],
  ["gun",("rad","Enquanto eles estiverem de pé, nada com rodas passa.")],
  ["tank",("cap","E nós temos lagartas."),("rad","Foi o que eu pensei.")],
  ["crew",("ati","Quatro canhões contra um. Gostei."),("mot","Você é doente, Caio.")]],
 "steps":[
  obj("Entre no bairro da fábrica"),
  say(("cap","Mesma regra de sempre. Ninguém fica parado na linha de tiro."),("mot","E se eu tiver que parar?"),("cap","Para atrás de alguma coisa grossa.")),
  amb(.2), go(1,-2), save, gun(2,-4), say(("rad","Primeiro canhão no cruzamento a nordeste. Usem os prédios.")),
  obj("Destrua o primeiro canhão"), clear, save,
  say(("ati","Um. Faltam três."),("rad","O segundo tá mais a oeste, perto da caixa d'água. E ele tem companhia.")),
  go(-1,-4), go(-2,-5), gun(-3,-7), pack(4), obj("Destrua o segundo canhão e a escolta"), clear, save,
  say(("fog","Capitão, deixa eu apertar os parafusos. Um minuto."),("cap","Um minuto.")),
  obj("Espere o reparo"), hold(45,.15,"Proteja o reparo"),
  say(("fog","Pronto. Ela aguenta mais um pouco."),("mot","Ela sempre aguenta mais um pouco.")),
  obj("Atravesse a vila operária"), supply, amb(.3), go(-3,-8), go(-1,-9),
  talk(("mot","Olha essas casas. Tem roupa no varal ainda."),("fog","Saíram correndo."),("ati","Ou não saíram."),("cap","Chega. Olho na rua.")),
  near(3), say(("mot","!Saindo das casas! Eles tavam dentro das casas!")), clear, save,
  say(("rad","Fornalha, os últimos dois canhões cobrem um ao outro. Se atacar um, o outro atira."),("ati","Então a gente ataca rápido."),("cap","Então a gente ataca pelo lado. Beto, contorna.")),
  obj("Contorne pelo leste"), go(2,-9), go(3,-11), gun(1,-12), gun(3,-13), obj("Destrua os dois últimos canhões"), clear, save,
  talk(("ati","!Quatro! Quatro de quatro!"),("cap","Farol, bateria destruída. Caminho livre."),("rad","Bom trabalho, Fornalha. Só que os tiros acordaram o bairro inteiro."),("mot","Claro que acordaram.")),
  obj("Volte à caixa d'água"),
  talk(("rad","Fornalha, tem um grupo grande juntando perto da caixa d'água. Se deixar, eles fecham a rua atrás de vocês."),("cap","Então a gente não deixa.")),
  go(1,-11), go(-1,-10), near(4), clear, save, go(-2,-11), pack(6), say(("ati","!São muitos! São muitos mesmo!"),("cap","!Então não erra!")), clear, supply, save,
  go(0,-13), obj("Resista ao contra-ataque"), hold(170,.85,"Resista ao contra-ataque"), save,
  say(("cap","Situação."),("fog","Casco remendado, caldeira viva."),("ati","Munição tem. Paciência, não."),("mot","Eu quero ir pra casa."),("cap","Todos queremos, Beto. Norte.")),
  obj("Siga a trilha do comboio"), amb(.25), go(1,-14), go(0,-15),
  talk(("ati","Marcas de roda. Fundas. O comboio passou por aqui."),("fog","E essas outras marcas?"),("cap","Isso não é roda."),("mot","Cada uma é do tamanho do tanque, capitão."),("cap","Eu vi, Beto. Eu vi."))]})

M.append({"title":"O Comboio","place":"Setor dos Armazéns, 18h50","seed":33,"look":"fog",
 "brief":"Encontrar o comboio perdido na neblina e trazer os sobreviventes.",
 "cut":[
  ["street",("rad","A neblina desceu. Fornalha, vocês vão ter que ir no ouvido.")],
  ["creatures",("cap","Eles caçam pelo som. Motor alto chama. Tiro chama mais.")],
  ["crew",("fog","Então a gente vai devagar."),("mot","Devagar no escuro, com monstro. Perfeito.")]],
 "steps":[
  obj("Procure o comboio na neblina"),
  say(("rad","Último sinal deles veio dos armazéns. Seis caminhões, quarenta pessoas."),("cap","Quarenta?"),("rad","Eram quarenta.")),
  go(-1,-1), go(-2,-3), save, obj("Pare e escute"),
  talk(("cap","~Para o motor. Vamos ouvir.")), listen(8),
  talk(("fog","~Tem alguém batendo numa porta. Lá na frente."),("ati","~Pessoa ou bicho?"),("fog","~Bicho não bate três vezes e espera."),("cap","~Beto, devagar.")),
  obj("Siga as batidas"), go(-3,-5), pack(4),
  say(("mot","!Não era só gente batendo!")), clear, save,
  talk(("cap","Caminhão um. Vazio."),("ati","Tem sangue na lona."),("cap","E pegadas saindo. Alguém correu."),("fog","Então ainda dá tempo.")),
  obj("Siga as pegadas"), amb(.15), go(-1,-6), go(1,-7), supply, save,
  talk(("rad","Fornalha, ouvi vocês. Continuem para o leste."),("cap","Farol, como você sabe que a gente tá aqui?"),("rad","Continuem para o leste."),("mot","~Credo. Que voz foi essa?"),("cap","Interferência. Segue.")),
  go(3,-7), near(4), say(("ati","!Emboscada! Mandaram a gente direto pra eles!")), clear, save,
  talk(("mot","O Farol mandou a gente pra cá, capitão."),("cap","O Farol não enxerga a rua. Erro acontece."),("mot","Erro. Certo.")),
  obj("Volte para os armazéns"), amb(.2), go(2,-9), go(0,-10), obj("Pare e escute"),
  talk(("cap","~De novo. Silêncio.")), listen(8),
  talk(("fog","~Vozes. São vozes! No armazém do cruzamento!"),("cap","Achamos. Beto, encosta. Caio, cobre a rua.")),
  go(-1,-11), save,
  talk(("cap","Ouçam! Aqui é o tanque Fornalha! Subam no caminhão que ainda anda!"),("fog","São doze. Só doze."),("cap","Doze é doze. Segurem o cruzamento.")),
  hold(180,.9,"Proteja o embarque dos sobreviventes"),
  say(("fog","!Embarcaram! Podem ir, podem ir!"),("cap","Caminhão na nossa frente não, atrás. A gente abre.")),
  save, obj("Escolte o caminhão para o norte"), amb(.35), go(-2,-12), pack(4), say(("cap","!Homem-bomba no meio deles! Longe do caminhão!")), clear, go(0,-14), go(1,-15),
  talk(("rad","Fornalha... Fornalha... aqui é o Farol. Onde vocês estavam? Eu chamei a tarde inteira."),("cap","Você falou com a gente faz uma hora."),("rad","Negativo. Meu rádio ficou mudo desde o meio-dia."),("mot","Então quem tava falando com a gente?"),("cap","...Desliga esse rádio, Beto."))]})

M.append({"title":"O Sineiro","place":"Colina da Catedral, 23h30","seed":48,"look":"night",
 "brief":"Atravessar a colina sem acordar o gigante. Se acordar, derrubar.",
 "cut":[
  ["street",("rad","O caminhão só passa pela colina. E a colina tem dono.")],
  ["giant",("rad","Catorze metros. Três pernas. Usa o sino da catedral como cabeça.")],
  ["giant",("cap","E o olho?"),("rad","O olho fica embaixo do sino. Luz amarela, tá procurando. Luz vermelha, corre.")],
  ["crew",("ati","Eu acerto um olho desse tamanho."),("fog","Ele também acerta a gente, Caio.")]],
 "steps":[
  obj("Suba a colina sem chamar atenção"),
  say(("cap","Sem tiro à toa. Se a luz passar por nós, ninguém respira."),("mot","Eu já não tô respirando.")),
  go(1,-2), giant(-2,-6), toll, save,
  talk(("mot","~Tá ali. Meu Deus, ele tá ali."),("cap","~Usa os prédios. Rua por rua.")),
  obj("Evite a luz do Sineiro"), go(2,-4), go(3,-6), listen(6),
  talk(("fog","~Tá passando. Tá passando..."),("ati","~Eu tenho o olho na mira, capitão."),("cap","~Ainda não.")),
  go(2,-8), save,
  talk(("mot","~Capitão, a rua acaba aqui. Só dá pra passar por ele."),("cap","Então acabou o silêncio. Ana, perfurante. Caio..."),("ati","Senhor."),("cap","!Agora pode!")),
  obj("Derrube o Sineiro: atire no olho"), clear, save,
  talk(("mot","!A gente matou ele! A gente matou um sino!"),("fog","Eu não acredito."),("ati","Eu acredito. Fui eu."),("cap","Comemora andando. O barulho vai trazer o resto.")),
  obj("Desça a colina"), amb(.4), go(0,-9), pack(5), clear, supply, save, go(-2,-10),
  say(("rad","Fornalha, o caminhão com os sobreviventes passou. Doze pessoas vivas. Obrigado."),("cap","Farol, qual é o nome do seu cachorro?"),("rad","Quê? Eu não tenho cachorro."),("cap","Certo. É você mesmo."),("mot","Boa, capitão.")),
  go(-3,-12), gun(-2,-14), pack(3), obj("Rompa a barreira no pé da colina"), clear, save,
  hold(150,.8,"Segure a posição até a estrada abrir"), go(0,-14),
  talk(("fog","Mais sinos. Longe."),("ati","Quantos?"),("fog","Mais de um."),("cap","Amanhã a gente conta."))]})

M.append({"title":"Carvão","place":"Pátio Ferroviário, 14h20","seed":57,"look":"grey",
 "brief":"A fornalha está quase vazia. Chegar ao depósito de carvão e sair de lá inteiro.",
 "cut":[
  ["crew",("fog","Capitão, acabou. Estou queimando os bancos."),("mot","Eu tava sentado nesse banco.")],
  ["street",("rad","Tem um depósito no pátio ferroviário. Ninguém vai lá faz um mês.")],
  ["creatures",("ati","Ninguém vai lá por quê?"),("rad","Porque ninguém volta.")],
  ["tank",("cap","Sem carvão a gente também não volta. Vamos.")]],
 "steps":[
  obj("Siga para o pátio ferroviário"),
  say(("fog","Devagar no acelerador, Beto. Cada pá conta."),("mot","Devagar é o meu nome do meio."),("ati","Seu nome do meio é Aparecido.")),
  amb(.3), go(2,-1), go(3,-3), save, pack(5), say(("ati","!De cima! Tão descendo dos vagões!")), clear, save,
  talk(("cap","Eles tão guardando o carvão?"),("fog","Tão dormindo nele. É preto, é seco e segura o calor."),("mot","Monstro folgado.")),
  obj("Contorne os vagões tombados"), go(2,-5), go(0,-5), gun(-1,-7), pack(3), obj("Destrua o canhão do pátio"), clear, save,
  obj("Chegue ao primeiro depósito"), go(-2,-6), go(-3,-8),
  talk(("fog","Vazio. Alguém levou tudo."),("cap","Marca de pá. Isso foi gente."),("ati","Gente viva?"),("cap","Olha o chão, Caio."),("ati","...Ah.")),
  near(5), say(("mot","!Tavam esperando debaixo da lona!")), clear, supply, save,
  obj("Vá ao depósito do norte"), amb(.35), go(-1,-9), go(1,-10), obj("Pare e escute"), listen(7),
  talk(("ati","~Escuta. Tá respirando."),("mot","~O que tá respirando?"),("ati","~A pilha de carvão."),("cap","~Todo mundo pronto. No três. Um, dois...")),
  near(7), say(("cap","!Três! Três! Fogo à vontade!")), obj("Limpe o ninho"), clear, save,
  talk(("fog","!Carvão! Carvão de verdade! Olha que coisa linda!"),("mot","Ela tá chorando?"),("fog","É a poeira, Beto.")),
  hold(170,.9,"Proteja o carregamento de carvão"), supply, save,
  say(("fog","Cheia até a boca. Agora sim."),("rad","Fornalha, cuidado na saída. Um Sineiro ouviu a festa.")),
  obj("Saia do pátio"), amb(.2), go(2,-12), giant(-1,-14), toll,
  talk(("cap","Ele tá entre a gente e a saída."),("ati","Dessa vez eu sei onde fica o olho.")),
  obj("Derrube o Sineiro do pátio"), clear, save, go(1,-14), pack(5), clear, go(0,-15),
  talk(("cap","Farol, temos carvão. Farol?"),("rad","Aqui... não... não venham..."),("cap","Farol, repete."),("mot","Ele deve ter ido buscar café."),("cap","É. Deve ter sido isso."))]})

M.append({"title":"Silêncio no Rádio","place":"Torre do Farol, 06h10","seed":64,"look":"red",
 "brief":"O Farol parou de responder. Chegar à torre e descobrir quem está falando.",
 "cut":[
  ["crew",("mot","Farol, aqui é a Fornalha. Responde."),("mot","Farol. Responde, cara.")],
  ["street",("rad","Fornalha... sigam... para o leste..."),("ati","É aquilo de novo.")],
  ["creatures",("cap","Os uivadores não chamam só uns aos outros. Eles aprenderam a chamar a gente.")],
  ["tank",("cap","A torre fica no caminho. Se tiver alguém vivo lá, a gente busca.")]],
 "steps":[
  obj("Siga para a Torre do Farol"),
  say(("fog","Tá tudo vermelho. O céu."),("cap","É a usina queimando. Não olha muito.")),
  amb(.25), go(-1,-2), go(1,-4), save,
  talk(("rad","Fornalha. Parem o tanque. Desliguem o motor. É uma ordem."),("cap","Não para, Beto."),("mot","Não ia parar nem se o senhor pedisse.")),
  pack(5), obj("Não obedeça à voz. Continue"), clear, save,
  go(3,-5), go(2,-7), supply,
  talk(("rad","Ana... Ana, abre a escotilha..."),("fog","Ele sabe meu nome."),("cap","Ele ouviu a gente falar. Só isso. Ana, olha pra mim. Carvão."),("fog","Carvão. Certo. Carvão.")),
  near(4), clear, save, obj("Cale os uivadores no caminho"), go(0,-8), pack(6), clear, go(-2,-9), save,
  talk(("ati","Torre à vista. A luz tá acesa."),("cap","Encosta. Vamos ligar o cabo direto na antena.")),
  talk(("mot","Tem um corpo na escada da torre."),("cap","Uniforme nosso?"),("mot","Era.")),
  obj("Busque o cabo no caminhão tombado"), amb(.35), go(-3,-8), pack(4), clear, save,
  talk(("fog","Achei o cabo. Cinquenta metros. Tem que dar."),("rad","Fornalha... Beto... sua mãe tá aqui..."),("mot","Minha mãe morreu faz seis anos."),("cap","Eu sei, Beto. Dirige."),("mot","!Eu vou passar por cima desse bicho! Eu juro que vou!")),
  near(5), clear, save,
  obj("Chegue à torre"), go(-1,-10), giant(2,-13), toll,
  hold(190,.9,"Proteja a torre enquanto Ana liga o cabo"), save,
  talk(("rad","...alguém... aqui é o Farol, o de verdade! Tô no porão! A porta tá segurando, mas não muito!"),("cap","Qual é o nome do seu cachorro?"),("rad","!Eu já falei que não tenho cachorro, desgraçado! Me tira daqui!"),("mot","É ele!"),("ati","É ele, com certeza.")),
  obj("Limpe a rua para o resgate"), near(5), clear, save,
  talk(("rad","Tô dentro. Nossa, como isso aqui é apertado."),("fog","Bem-vindo à Fornalha. Não encosta em nada."),("rad","O último trem sai hoje, capitão. Se a estação cair, não tem outro."),("cap","Então ela não vai cair.")),
  obj("Rompa o cerco para o norte"), amb(.4), go(-3,-12), gun(-1,-13), pack(4), clear, save, go(1,-14), go(0,-15),
  talk(("rad","~Escutem. Conta os sinos."),("mot","~Um... dois... três."),("ati","Três. Tá bom. Eu tenho munição pra três."),("fog","Você tem mesmo?"),("ati","Não."))]})

M.append({"title":"Viaduto","place":"Viaduto Leste, 13h35","seed":76,"look":"fog",
 "brief":"Abrir o viaduto para o trem passar antes que os Sineiros cheguem.",
 "cut":[
  ["crew",("rad","O trilho passa por baixo do viaduto. Se ele cair em cima da linha, o trem não sai.")],
  ["gun",("rad","E eles colocaram canhões apontados pros pilares.")],
  ["giant",("mot","Desde quando bicho sabe derrubar ponte?"),("cap","Desde que alguém ensinou, Beto.")],
  ["crew",("cap","Quatro alvos, pouca visão, pouco tempo."),("ati","O de sempre, então.")]],
 "steps":[
  obj("Avance até o viaduto"),
  say(("rad","Vocês sempre conversam tanto assim aqui dentro?"),("fog","Isso é a gente quieto."),("rad","Nossa.")),
  amb(.3), go(1,-1), go(3,-2), pack(5), clear, save,
  talk(("rad","Primeiro canhão perto do pilar oeste."),("ati","Eu não enxergo nada nessa neblina."),("cap","Espera ele atirar. Aí você enxerga."),("mot","!Que plano maravilhoso!")),
  gun(2,-4), gun(0,-5), obj("Destrua os canhões dos pilares"), clear, save,
  go(1,-6), go(-1,-7), near(6), say(("rad","!Tem uma mão na janela! Tem uma mão na janela!"),("fog","!Bate nela com a pá!")), clear, supply, save,
  obj("Limpe a linha do trem"), go(-3,-7), go(-2,-9),
  talk(("cap","Tem vagão tombado na linha."),("mot","Eu empurro."),("fog","Com a Fornalha?"),("mot","Com jeitinho.")),
  hold(120,.8,"Segure enquanto Beto empurra o vagão"), save,
  say(("mot","!Foi! Saiu! Linha limpa!"),("ati","Arranhou a pintura."),("mot","Que pintura?")),
  obj("Destrua os últimos canhões"), amb(.35), go(0,-10), gun(2,-11), gun(3,-13), pack(4), clear, save,
  talk(("rad","~Parem. Escutem."),("cap","~Desliga, Beto.")), obj("Pare e escute"), listen(8),
  talk(("fog","~Passos. Pesados. Vindo pra cá."),("rad","~É o primeiro dos três. Veio na frente."),("cap","Então ele morre na frente.")),
  giant(0,-14), toll, obj("Derrube o batedor"), clear, save,
  hold(160,.95,"Defenda o viaduto"), save, supply, go(1,-14), go(0,-15),
  talk(("rad","Viaduto de pé, linha limpa. O maquinista mandou um abraço."),("ati","Manda ele mandar café."),("cap","Dorme quem puder. Amanhã é a estação."),("mot","Alguém consegue dormir?"),("fog","O Caio já tá roncando, Beto."))]})

M.append({"title":"Estação Norte","place":"Estação Norte, 17h00","seed":85,"look":"dusk",
 "brief":"Segurar os Sineiros longe da estação até o último trem partir.",
 "cut":[
  ["crew",("rad","Duzentas pessoas na plataforma. O maquinista precisa de tempo.")],
  ["giant",("rad","Três Sineiros vindo do sul, e o resto da cidade atrás. A gente tá entre eles e o trem.")],
  ["tank",("cap","A gente sempre esteve.")],
  ["crew",("cap","Escutem. Foi uma honra dividir esse caixão com vocês."),("mot","Não fala assim, capitão."),("ati","Ele fala assim toda vez, Beto."),("fog","Pressão em cem por cento. Ela tá pronta.")]],
 "steps":[
  obj("Avance para a linha de defesa"),
  say(("cap","Última corrida, pessoal. Beto, tudo que ela tiver."),("mot","!Então segura!")),
  amb(.35), go(0,-2), pack(4), clear, go(2,-4), save, gun(3,-6), gun(1,-7), obj("Limpe os canhões da avenida"), clear, save, supply,
  say(("rad","O trem tá carregando. Quarenta por cento."),("ati","Fala pra eles correrem.")),
  go(1,-8), giant(-2,-10), toll, talk(("mot","!Primeiro sino! À esquerda!")), obj("Derrube o primeiro Sineiro"), clear, save,
  say(("ati","!Um! Quem é o próximo?"),("cap","Não provoca, Caio.")),
  go(-1,-9), hold(150,.9,"Segure o cruzamento"), save, supply,
  talk(("rad","Setenta por cento. Vocês tão ouvindo isso?"),("fog","Dois sinos. Juntos."),("cap","Então a gente separa eles. Usa os prédios.")),
  giant(-3,-13), obj("Derrube o segundo Sineiro"), clear, save, go(1,-11), giant(3,-14), pack(3), obj("Derrube o último Sineiro"), clear, save,
  talk(("mot","!Acabou! Acabaram os três!"),("rad","!Fornalha, o trem tá pronto! Voltem agora!"),("fog","~Capitão... O chão tá tremendo."),("cap","Todo mundo que sobrou na cidade tá vindo pra cá.")),
  obj("Recue até a estação"), amb(.7), go(0,-13), go(0,-15), save,
  talk(("cap","Farol, manda o trem sair."),("rad","E vocês?"),("cap","A gente segura a porta.")),
  hold(210,1.0,"Segure a Estação Norte até o trem partir"),
  talk(("rad","!Tá andando! O trem tá andando!"),("mot","!Vai! Vai! Vai!"),("fog","!Conseguiram! Eles conseguiram!"),("cap","Beto. Segue o trilho."),("mot","Pra onde, capitão?"),("cap","Pro norte. Como sempre."))],
 "end":[
  ["street",("cap","O último trem saiu às dezoito e doze.")],
  ["tank",("cap","Duzentas e doze pessoas. Eu contei.")],
  ["crew",("ati","Capitão. O sino parou."),("fog","Silêncio bom?"),("cap","É, Ana. Dessa vez é o bom.")],
  ["street",("mot","Alguém tem pão?"),("ati","Vou te matar, Beto.")]]})

if __name__ == "__main__":
    p=os.path.join(os.path.dirname(__file__),"..","story","story.json")
    json.dump({"barks":BARKS,"chats":CHATS,"missions":M},open(p,"w",encoding="utf8"),ensure_ascii=False,separators=(",",":"))
    print(sum(len(m["steps"]) for m in M),"steps")
