# Guia do BOAR

## O que é o BOAR
O BOAR é um assistente de pesquisa com IA que roda inteiro no seu celular. Ele responde a partir de uma biblioteca guardada no celular e lista embaixo da resposta as fontes que usou, para você conferir. Depois de configurado, funciona sem internet, e suas perguntas nunca saem do celular. BOAR é o nome do app; o Boar é só o mascote.

## Funcionando offline
O BOAR usa a internet só para baixar o que precisa: na configuração inicial (o modelo de respostas, o modelo de busca e um pacote de conhecimento) e, depois, só se você quiser baixar outro modelo ou pacote, ou buscar modelos no Hugging Face. Fora isso, tudo roda no celular, e o modo avião não atrapalha. A etiqueta ONLINE / OFFLINE ao lado de "BOAR", no topo da conversa, mostra se o celular está conectado; o BOAR responde do mesmo jeito nos dois casos.

## Configurando o BOAR
A primeira abertura pergunta duas coisas: o idioma (depois Começar) e o modelo de respostas (um vem recomendado para a memória do seu celular). Toque em Continuar: quando há espaço, o BOAR baixa na hora o pacote de conhecimento Enciclopédia. Só quando falta espaço ele pede para escolher entre Enciclopédia e Essencial, e diz o que a maior acrescenta (cerca de 284 MB, 49.000 artigos da Wikipédia a mais; os modelos são os mesmos). Enquanto baixa, um guia curto mostra: Do seu jeito, Seus arquivos, Como o BOAR responde, Como perguntar, Sua primeira pergunta, o PIN, Notificações e Privacidade e memória. Toda página tem Agora não, e toda escolha pode ser mudada depois. Se os downloads pararem, toque em Baixar de novo; se o celular ficou sem internet, toque em Tentar de novo quando ela voltar. Se você fechar o BOAR antes de terminar, a configuração recomeça do primeiro passo com suas escolhas guardadas, e o download continua de onde parou. Quando tudo chegar, toque em Abrir o BOAR. Para rodar a configuração de novo: Configurações → Recomeçar → Rodar a configuração de novo.

## Fazendo perguntas
Escreva a pergunta embaixo, na conversa, e toque em enviar. Pergunte em português ou em inglês. Perguntas claras e específicas funcionam melhor: diga do que você está falando ("Como tratar uma queimadura leve?", "Quando a Torre Eiffel foi construída?"). Uma conversa vazia sugere Temas de pesquisa para começar. Enquanto o BOAR trabalha, uma linha embaixo da pergunta diz o que ele está fazendo (buscando, raciocinando, escrevendo) e há quanto tempo. Toque em parar para encerrar a resposta antes; o que já foi escrito e as fontes encontradas até ali ficam. Comece uma conversa nova com o + no topo da conversa ou com Nova conversa no menu. Toque e segure uma mensagem sua para colocá-la de volta na caixa de texto.

## Estilos de resposta
O botão de estilo à esquerda de onde você escreve escolhe como o BOAR responde:
- Sucinto e Direto: respostas curtas.
- Completo e Detalhado: explicações completas. É o padrão. Primeiro uma resposta direta, depois só os detalhes que as fontes sustentam, em no máximo cerca de 150 palavras.
- Arquivos locais: responde só a partir dos seus arquivos.
O estilo vale para as próximas perguntas até você mudar. Perguntas de saúde e sobre frase-semente sempre recebem resposta curta, com um aviso embaixo, e cumprimentos recebem uma resposta breve. O Máximo de tokens de saída, o tamanho máximo de uma resposta, é Automático pelo estilo (Avaliação → Ajustes do aparelho → Respostas); se uma resposta parar nesse limite, ela oferece permitir mais e refazer.

## Pesquisa Profunda
A Pesquisa Profunda (Deep Research) é para perguntas grandes. Ligue com o botão 🔬 no topo da conversa ou na janela do botão de estilo. O BOAR divide a pergunta em 2 ou 3 menores, pesquisa a biblioteca para cada uma e escreve uma resposta mais longa, com fontes. Com ela ligada, a caixa de texto mostra "Pergunta para o Deep Research…". É mais lenta que uma resposta normal: alguns minutos no modelo menor. Funciona com Sucinto e Direto e com Completo e Detalhado; com Arquivos locais, o BOAR responde normalmente. Num aparelho com 12 GB de memória e contexto do modelo de pelo menos 4.096 tokens (o padrão nele), a Pesquisa Profunda lê mais dos principais artigos para cada pergunta menor, com ou sem o interruptor Ler mais fontes.

## Arquivos locais
Arquivos locais deixa o BOAR responder a partir dos seus documentos: notas, PDFs e planilhas (.txt, .md, .csv, .json e .pdf com texto selecionável; PDFs escaneados ou protegidos por senha não podem ser lidos, e arquivos muito grandes são recusados). No menu, abra Conhecimento → Arquivos locais e toque em Selecionar Arquivos e Importar, ou adicione arquivos na configuração inicial. Os arquivos ficam em coleções, cada uma com seu interruptor: só as coleções ligadas são pesquisadas. Toque em Perguntar sobre eles, ou escolha o estilo Arquivos locais, e pergunte: sobre um arquivo pelo nome, ou peça um resumo de todos. Se seus arquivos não tiverem a resposta, o BOAR diz que não encontrou nos seus Arquivos locais, em vez de inventar. Seus arquivos ficam no celular.

## Pacotes de conhecimento
Pacotes de conhecimento são as bibliotecas que o BOAR pesquisa, guardadas no celular. O pacote Wikipedia Vital Articles tem cerca de 49.000 artigos (cerca de 284 MB). Gerencie em menu → Conhecimento → Conhecimento BOAR: veja o que está instalado, use Baixar ou Remover. Um pacote é baixado uma vez; depois funciona offline.

## Fontes embaixo da resposta
Acima de cada resposta que usou a biblioteca vêm as fontes, numeradas: com as Respostas em etapas (ligadas por padrão), as citações que o BOAR tirou delas; senão, uma linha por fonte. São artigos da biblioteca ou, com Arquivos locais, os seus arquivos. Toque numa fonte para ver o trecho. "Ler o artigo inteiro ›" abre o artigo ou arquivo completo, offline, com a parte que o BOAR usou marcada. Respostas rápidas, como cumprimentos e as respostas instantâneas dos plugins, não têm fontes. Toque num [n] da resposta para ler o trecho.

## Embaixo da resposta
Cada resposta pronta mostra quanto tempo levou e a velocidade com que foi escrita. Embaixo dela: ▲ e ▼ para avaliar, ⧉ para copiar, 💭 para ver o raciocínio do modelo quando houver, e 🧩 para as ações dos plugins que você ligou. Embaixo da última resposta, Seguir adiante oferece o próximo passo: Continuar depois de uma resposta Sucinta (o BOAR segue a partir dela), Pesquisar isto depois de uma Detalhada (a mesma pergunta com a Pesquisa Profunda).

## Modelos
O modelo de respostas é quem escreve as respostas. A configuração inicial recomenda um para a memória do seu celular: Qwen3 4B (cerca de 2,5 GB) em celulares com 12 GB de memória, Qwen3 1.7B (cerca de 1,1 GB) nos menores. Nos celulares de 12 GB, o LFM2.5 8B aparece marcado como a opção rápida. O catálogo também tem o Llama 3.2 3B (cerca de 2 GB, Built with Llama, sob a Llama 3.2 Community License da Meta) e, como opção para celulares com 12 GB de memória, o Ling 3.0 tiny (cerca de 4,6 GB, uma mistura de especialistas da inclusionAI sob a Licença MIT). Abra Catálogo de Modelos no menu: veja o que está instalado, use Selecionar e Usar para trocar de modelo, Baixar para baixar um, ou Remover para apagar o que não precisa. Um selo colorido mostra se cada modelo cabe na memória do celular. Se faltar o modelo de busca do BOAR, um aviso no topo do Catálogo de Modelos diz isso. Modelos maiores respondem melhor, mas são mais lentos e precisam de mais memória. O nome do modelo que está respondendo aparece embaixo de "BOAR", no topo da conversa.

## Encontrando mais modelos
Descobrir modelos GGUF, no Catálogo de Modelos e na configuração inicial, busca mais modelos no Hugging Face. Precisa de internet só enquanto busca e baixa, e as palavras da busca vão para o Hugging Face. Esses modelos não são verificados pelo BOAR. Modelos que exigem conta no Hugging Face não podem ser baixados pelo BOAR. Se um modelo talvez não caiba na memória do celular, o BOAR avisa antes de carregar e oferece carregar mesmo assim ou escolher outro modelo.

## Bloqueio por PIN
Um PIN (de 4 a 8 dígitos) tranca o BOAR e protege suas conversas. Defina em Configurações → Bloqueio por PIN (Definir um PIN, Trocar o PIN, Remover o PIN) ou na configuração inicial. Com o PIN ligado, o BOAR pede o PIN quando você abre o app e de novo depois de um minuto em segundo plano, suas conversas ficam guardadas criptografadas com uma chave que só o seu PIN abre, e a tela do BOAR fica em branco nos apps recentes, em capturas e em gravações de tela. Depois de várias tentativas erradas, o BOAR faz você esperar antes de tentar de novo, cada vez mais.

## Esqueci o PIN
Se você esquecer o PIN, toque em "Esqueceu o PIN?" na tela do PIN. Sem o PIN, suas conversas não podem ser abertas, nem por nós; por isso o BOAR oferece apagá-las, junto com seus Arquivos locais e o que os plugins criaram, e depois remove o PIN. Toque em Apagar conversas e arquivos antes do fim da contagem para confirmar; senão, nada é apagado. Modelos e pacotes de conhecimento ficam. Se não der para apagar tudo, o PIN continua ativo para você tentar de novo.

## Notificações
Enquanto escreve uma resposta, o BOAR mostra a notificação "O BOAR está respondendo…"; toque nela para voltar. O Android pede sua permissão uma vez, na configuração inicial ou na conversa. Sem ela, as respostas continuam quando você troca de app; você só não vê que o BOAR está trabalhando. Para ligar depois, use Permitir notificações ou as configurações do Android para o BOAR.

## Aparência e tamanho do texto
Configurações → Exibição e tema muda o tema; o texto segue o tamanho de texto do iPhone. Todos os temas estão sempre disponíveis: Moonlight (o padrão), Campfire e os outros aparecem ali, prontos para escolher.

## Boarverse e Avatares do Boar
O Boarverse é uma camada divertida, sempre ligada no BOAR (o BOAR Simple não o tem): usar o BOAR libera Avatares do Boar, personagens que você pode usar como a imagem do BOAR na conversa, no menu e na tela do PIN. O primeiro, o próprio mascote do BOAR, vem com a sua primeira resposta. Quando você libera um, o BOAR avisa "Novo avatar". Escolha um em Avatar do Boar, em Configurações → Exibição e tema, que mostra alguns; o último quadro, Todos, abre todos os avatares com as pistas. Tudo é contado no celular e nunca sai dele.

## Respostas em etapas
As respostas chegam em etapas (Respostas em etapas, já embutido): primeiro as citações das fontes, depois a resposta, escrita de uma vez, e a conferência dos números. Pare quando bastar. Citações em etapas, nos Ajustes do aparelho da Avaliação (Catálogo de Modelos → Avaliação), desliga.

## Plugins
Os Plugins são ferramentas extras no menu e nas respostas. Abra Plugins no menu: uma linha por plugin com o que ele faz e um interruptor para ligar ou desligar ali mesmo. Toque num plugin para a página dele e as configurações próprias; Mostrar em blocos mostra em grade. Os plugins testados começam ligados (Vitals, Designer, Press, Calculadora, Distância, Fatos, Cohazard, Cartões); os outros começam desligados. A página de cada plugin tem o seu interruptor no topo, e o botão de plugins no topo da conversa lista os plugins que você usou por último e, em DESLIGADOS, os que você desligou na página deles, para ligar de novo. O Cohazard, o cartão de segurança do monóxido de carbono, só pode ser desligado depois que o BOAR pergunta. Alguns plugins respondem na hora, sem o modelo, e aí a resposta oferece "Perguntar ao BOAR". Plugins com ações as colocam no 🧩 embaixo das respostas. Configurações → Plugins tem o interruptor Plugins para todos eles e escolhe a animação de espera: Rastro do Boar ou Chuva da Matrix.

## Os plugins
- Vitals: veja o celular trabalhar: calor, o clock de cada núcleo, a memória e o chip.
- Calculadora: respostas exatas para contas do dia a dia (bateria, consumo, trilha, câmbio, água, temperatura, duração), na hora. Contas simples e porcentagens ainda vão para o modelo.
- Fatos: um dado sobre um país, cidade, montanha, rio, monumento ou prêmio, de uma tabela da Wikidata.
- Cohazard: uma resposta fixa de segurança sobre monóxido de carbono ao usar aparelhos a combustível em lugar fechado.
- Distância: a distância entre duas cidades, e quanto tempo a pé, de bicicleta ou de carro, como estimativa.
- Designer: desenha uma ilustração a partir de poucas palavras com o Image Playground da Apple, no aparelho, onde o Apple Intelligence está ligado. Começa desligado.
- Press: junte respostas numa cesta e compile tudo num PDF ou arquivo Markdown.
- Cartões: pelo 🧩 embaixo de uma resposta, Criar um cartão: o modelo escolhe um gráfico de barras, linha ou pizza, uma tabela, passos, uma comparação ou fatos principais, a partir da resposta, de respostas anteriores da conversa e das fontes da resposta, e o BOAR desenha. Todo número precisa estar em uma delas; o que não estiver fica de fora e é listado. Troque os mesmos dados entre barras, linha, pizza e tabela, copie ou abra em tela cheia. Embaixo do cartão, Tornar interativo cria uma pequena página interativa a partir da resposta; demora mais.
- Nomad: uma bússola com os sensores do celular, offline, sem precisar de localização.
- Lunar: a lua hoje e neste mês: fase, quanto está iluminada, a próxima lua cheia e nova.
- Guarda: corrige um sim/não ou vencedor que os próprios números ou datas do modelo contradizem.

## Configurações
As Configurações são uma página para todos: Exibição e tema (tema e Avatares do Boar), Idioma e voz, Conversas (Feedback tátil, Mostrar a velocidade ao responder, Ler mais fontes num aparelho com 12 GB de memória, Criatividade, resumos, títulos e quantas conversas guardar), Bloqueio por PIN, Plugins (o interruptor Plugins, a animação de espera e a lista), Recomeçar e Sobre o BOAR. Como o BOAR responde é o botão de estilo à esquerda de onde você escreve. Modelos e Conhecimento ficam no menu. As configurações avançadas ficam na Avaliação, pelo Catálogo de Modelos: veja Avaliação e ajustes do aparelho. Ler mais fontes, desligado por padrão, faz o BOAR ler mais dos principais artigos antes de responder: a resposta pode trazer mais detalhes, e a primeira palavra demora mais. Vale para a resposta normal, não para o Roteamento adaptativo, nem quando o contexto do modelo está abaixo de 4.096 tokens.

## Avaliação e ajustes do aparelho
Onde ficam as configurações avançadas? Na Avaliação de Modelos, pelo Catálogo de Modelos: abra o Catálogo de Modelos no menu e toque em Avaliação de Modelos, no fim da lista. A seção Ajustes do aparelho, fechada abaixo das execuções salvas, tem tudo: Motor (predefinições de velocidade, bateria e temperatura, e cada ajuste do motor), Respostas (Máximo de tokens de saída, Roteamento adaptativo, Citações em etapas, Trocas recentes antes de resumir), Memória (Liberar memória quando eu sair do BOAR, e em quanto tempo) e Diagnóstico (Mostrar detalhes técnicos, telemetria de hardware, Log de depuração). Os ajustes do motor valem para a conversa a partir da próxima resposta. Quando o ajuste da conversa não está no Automático, as Configurações mostram "Ajuste da conversa: personalizado, da Avaliação" com Voltar ao Automático. Nova avaliação testa modelos neste celular em quatro passos: Modelos (marque um ou mais), Como (Rápida, Média ou Completa, e os temas), Configuração do iPhone (Auto, ou Personalizado: uma configuração só para esta avaliação, o chat mantém a dele) e Pronto (o que vai rodar e em quanto tempo, mais ou menos), depois Começar. Enquanto roda, cada resposta aparece como um quadrado (verde passou, vermelho falhou, cinza para ler) sob o seu tema; no fim vêm o placar por tema e Rodar de novo. Execuções salvas lista cada execução com a sua nota; toque em uma para abrir. Uma execução feita com configuração Personalizada oferece Usar esta configuração no chat.

## Conversas e histórico
Suas conversas ficam no celular e aparecem em Sessões recentes, no menu. Configurações → Conversas define quantas conversas o BOAR guarda, se ele dá nome a elas sozinho, se resume conversas longas em segundo plano, e limpa o histórico. Ali também ficam o Feedback tátil (desligado por padrão), Mostrar a velocidade ao responder (desligado por padrão), que mostra os tokens por segundo no topo da conversa enquanto o BOAR escreve, e a Criatividade (Preciso, Equilibrado ou Criativo; Equilibrado por padrão), em que mais alto dá respostas mais variadas e mais detalhes inventados. Apague uma conversa pelo menu. Enquanto o BOAR responde, pare a resposta para trocar de conversa. Com o PIN ligado, as conversas ficam criptografadas.

## Entrada por voz
Toque no microfone dentro da caixa de texto para falar a pergunta. O BOAR usa o reconhecimento de voz do próprio celular, sem internet, no idioma do app (com Sistema, no do celular); um celular sem o pacote de fala desse idioma escuta no idioma dele. Num celular sem reconhecimento no aparelho, o microfone não aparece. Ligue ou desligue em Configurações → Idioma e voz.

## Idioma
As telas do BOAR estão em português e em inglês: escolha Sistema, English ou Português em Configurações → Idioma e voz. Você pode perguntar em qualquer um dos dois; para uma pergunta em português, o BOAR também pesquisa a biblioteca em inglês.

## Privacidade
O BOAR roda no celular: perguntas, respostas, arquivos e conversas ficam nele. Ele só usa a internet para baixar os modelos e pacotes que você escolher, e para mandar as palavras da busca ao Hugging Face quando você usa Descobrir modelos GGUF. Ele nunca envia suas perguntas para lugar nenhum.

## Fechar o BOAR
Fechar o BOAR, no menu, libera a memória que o modelo usa e fecha o app; se uma resposta ainda estiver sendo escrita, ele pergunta antes. Por padrão, o BOAR também libera o modelo assim que você sai do app e nenhuma resposta está rodando, para sobrar espaço para os outros apps. Para mudar: Catálogo de Modelos → Avaliação → Ajustes do aparelho → Memória.

## Recomeçar
Configurações → Recomeçar tem: Rodar a configuração de novo, Redefinir configurações e Apagar tudo. Redefinir configurações volta tema, estilo de resposta, Pesquisa Profunda, os ajustes do motor e opções de exibição ao padrão e abre a configuração inicial; modelos, pacotes, conversas, PIN e idioma ficam. Apagar tudo apaga modelos, pacotes, seus arquivos, todas as conversas, as configurações e o PIN, fecha o BOAR, e a próxima abertura começa a configuração; não dá para desfazer.

## Sobre o BOAR
Toque na marca do BOAR no topo do menu para abrir Sobre o BOAR: a versão, os links do projeto e os créditos.

## Quando algo dá errado
- Uma resposta está lenta: tente Sucinto e Direto, um Máximo de tokens de saída menor, um modelo menor no Catálogo de Modelos, ou desligue a Pesquisa Profunda.
- Um modelo não carregou: toque em Tentar de novo com menos memória, ou escolha outro modelo; um modelo grande demais para a memória do celular pode falhar.
- Uma resposta foi cortada porque o BOAR fechou: ela diz que foi interrompida; toque em Tentar de novo.
- O download parou na configuração inicial: toque em Baixar de novo, ou em Tentar de novo quando o celular estiver online.
