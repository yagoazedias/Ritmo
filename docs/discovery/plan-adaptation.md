# Discovery: adaptação automática do plano

> Status: proposta para aprovação do product owner. Nada aqui foi implementado ainda.
> Depende do registro de eventos (PR #7): esforço (RPE 1–10), dor no tornozelo e no joelho (0–10), chuva e calor excessivo.

## 1. Objetivo

Quando o corredor falta, sente dor ou acha o treino pesado demais, o resto do cronograma deve se ajustar sozinho, de forma conservadora e explicável. A meta do plano não muda: **5 km a 13 km/h (pace de 4:37/km)** ao fim das 24 semanas, ou um pouco depois se o plano precisar ser esticado.

O Ritmo **não é uma ferramenta médica**. As regras abaixo reduzem a carga diante de sinais de alerta. Elas não diagnosticam nada, e com dor forte ou persistente o app recomenda procurar um profissional.

## 2. O que a literatura diz

| Tema | Evidência | Como usamos |
|---|---|---|
| Picos de carga por sessão | Coorte de 5.200 corredores (Garmin-RUNSAFE, BJSM 2025): uma sessão **>10% mais longa que a mais longa dos últimos 30 dias** aumentou a taxa de lesão por sobrecarga (+64% com picos de 10–30%, +128% acima de 100%). A variação semanal de volume não teve associação significativa. [1] | Ao voltar de uma pausa, a primeira sessão nunca excede em mais de 10% a maior sessão concluída nos últimos 30 dias. |
| Progressão em iniciantes | Iniciantes que aumentaram o volume em **>30% em 2 semanas** tiveram mais lesões ligadas à distância do que os que aumentaram <10% (JOSPT 2014). O efeito sobre todas as lesões não foi significativo. [2] | O algoritmo só desacelera e nunca adianta semanas. O plano atual já mantém a sessão em cerca de 34 minutos e troca caminhada por corrida aos poucos. |
| Dor durante o treino | Modelo de monitoramento da dor (Thomeé; Silbernagel et al., AJSM 2007): **dor até 5/10** durante a atividade é aceitável se passar até a manhã seguinte e não piorar de semana para semana. Vale para tecidos moles, não para suspeita de fratura por estresse. [3] | Faixas de dor: 0–2 segue, 3–5 segura a progressão, 6 ou mais pausa. |
| Dor no joelho (dor patelofemoral) | É a lesão mais comum em iniciantes. As diretrizes (APTA 2020; revisão de 2020) recomendam **reduzir a carga e retomar gradualmente**, com repouso relativo como primeira medida quando há sobrecarga. [4][5] | Dor no joelho é tratada com mais cautela: adia os próximos treinos (pedido explícito do product owner) e retoma uma semana antes. |
| Pausas no treino | Não há consenso numérico forte. A prática de treinadores é: **1–2 dias perdidos, segue normal; até 1 semana, retoma com cautela; mais que isso, volta etapas**. [6] | Regressão proporcional ao tempo parado (tabela da seção 3.2). |
| Calor | O calor aumenta a frequência cardíaca e o esforço percebido no mesmo ritmo. A aclimatação é a principal prevenção de doença por calor. [7] | Um esforço alto num dia de calor não conta como "treino pesado demais", mas o app sugere horários mais frescos. |
| Chuva | Não encontrei evidência de que chuva exija mudar a carga. | Fica só como contexto no histórico, sem mudar o plano. |

## 3. Regras propostas

As regras rodam sempre que um resultado é salvo e quando o app abre (para detectar faltas). Cada ajuste gera uma **explicação curta** para o usuário e pode ser **desfeito**.

### 3.1 Dor (tornozelo ou joelho)

Vale a maior dor registrada na sessão, em treino concluído ou não feito.

| Dor | Ação |
|---|---|
| 0–2 | Segue o plano. |
| 3–5 | **Segura a progressão.** A próxima sessão repete a prescrição desta, até haver uma sessão com dor de 2 ou menos. |
| 3–5 em duas sessões seguidas | Trata como dor de 6 ou mais. |
| 6 ou mais, ou **qualquer dor no joelho a partir de 3** | **Pausa e recua.** Adia o próximo treino em pelo menos 2 dias (48 h sem correr), e a retomada volta uma semana do plano. |
| 6 ou mais em duas ocasiões em 14 dias | **Pausa o plano** e recomenda avaliação profissional. O plano só volta quando o usuário confirmar "estou sem dor". |

### 3.2 Faltas

O que conta é o tempo desde o último treino **concluído**. Os treinos não feitos não são "pulados": o plano continua de onde parou, e as datas seguintes andam para frente.

| Tempo sem treinar | Retomada |
|---|---|
| até 4 dias | Continua na próxima sessão. |
| 5 a 7 dias | Repete a semana atual desde o início. |
| 8 a 14 dias | Volta 1 semana. |
| 15 a 28 dias | Volta 2 semanas. |
| mais de 28 dias | Volta à metade da fase atual, no mínimo semana 1. |

Sempre vale a trava de pico: a primeira sessão da retomada respeita o limite de 10% sobre a maior sessão concluída nos últimos 30 dias. Se não respeitar, recua mais uma semana.

### 3.3 Esforço (RPE)

O esforço esperado para os treinos do plano (caminhada e corrida ou corrida contínua leve) fica entre 3 e 6.

| Sinal | Ação |
|---|---|
| RPE de 8 ou mais em duas sessões seguidas, sem calor | Repete a semana atual. |
| RPE de 9 ou 10 com calor excessivo | Não muda o plano. Sugere correr mais cedo e mais devagar. |
| RPE baixo (até 4) | Não adianta o plano, porque a progressão é limitada pela trava de pico e pela adaptação dos tecidos, não pelo fôlego. |

### 3.4 Prioridade

Quando várias regras disparam, vale a mais conservadora: **pausa > recuo > repetir > seguir**. As regras nunca deixam o plano avançar mais rápido do que o original.

## 4. Como o cronograma muda (técnico)

Hoje o cronograma é **fixo**: cada sessão do JSON tem uma data calculada, e só o reagendamento manual a move. Para "repetir semana" e "voltar semanas", ele passa a ser **sequencial**:

- **Posição no programa:** a próxima sessão a fazer, no formato semana e treino. Ela avança quando um treino é concluído e recua quando uma regra manda.
- **Datas futuras:** são geradas a partir da posição, com 3 treinos por semana (seg/qua/sex por padrão), no mínimo 1 dia de descanso entre eles e sem dois treinos no mesmo dia.
- **Repetições:** quando a prescrição é repetida, a nova ocorrência vira uma sessão derivada, com o id `w05-s1#2`. Assim o histórico continua ligado ao plano.
- **Ajustes guardados:** cada ajuste vira um `PlanAdjustment` no SwiftData, com data, regra, motivo, posição antes e depois. É isso que permite explicar e desfazer.
- **Lógica pura:** um `PlanAdapter` recebe o plano, os registros e a data de hoje e devolve as decisões. Ele não tem efeitos colaterais, o que deixa as tabelas acima fáceis de testar uma a uma.

As semanas 9 a 24 ainda não têm prescrição no JSON, então nelas o algoritmo só consegue mover datas.

## 5. Experiência do usuário

- **Aviso no card do dia,** por exemplo: "Plano ajustado: dor no joelho 4/10, próximo treino na sexta e retomando a Semana 4." Com os botões **Entendi** e **Desfazer**.
- **Na tela Evolução,** as semanas repetidas aparecem marcadas como "repetida", e a data prevista de término é atualizada.
- **Plano pausado por dor:** um card fixo com a recomendação de procurar um profissional e o botão "Estou sem dor, retomar".

## 6. Decisões tomadas

Decididas com o product owner em 28/12/2026 e implementadas no PR #9.

1. **Aplicar sozinho, com "Desfazer".** O ajuste entra na hora e um aviso no calendário explica o motivo. Um ajuste desfeito fica guardado, para a mesma situação não gerar outro.
2. **Joelho a partir de 3 adia.** O joelho usa uma régua mais rígida que o tornozelo (6 ou mais), porque a dor patelofemoral responde mal a manter a carga.
3. **O plano pode passar de 24 semanas.** Repetições empurram a data final. Não há compressão depois, porque ela contrariaria a trava de pico.
4. **A pausa por dor forte exige as duas coisas:** a confirmação "estou sem dor" e no mínimo 3 dias parado, contados a partir do treino com dor. Enquanto o plano está pausado, nenhuma outra regra dispara.

Detalhes de comportamento definidos na implementação:

- **"Não fiz" conta como treino usado.** A sessão não volta sozinha, mas a regra de faltas mede os dias desde o último treino *concluído* e repete o que ficou para trás.
- **Retomar após faltas refaz tudo até onde o programa tinha chegado**, incluindo os treinos perdidos, para nenhuma etapa da progressão ser pulada.
- **Faltas que pioram substituem o ajuste anterior.** Se 6 dias viram 10 sem treinar, o ajuste "repete a semana" é desfeito e entra o "volta uma semana".
- **A trava de pico vale em toda retomada por faltas.** Se a primeira sessão da semana escolhida tem mais de 10% de corrida a mais que a maior sessão concluída nos últimos 30 dias, a retomada recua mais uma semana, até a Semana 1.
- **Descanso imposto por dor não conta como falta.**

## Fontes

1. Frandsen JSB et al. *How much running is too much? Identifying high-risk running sessions in a 5200-person cohort study.* Br J Sports Med 2025;59(17):1203–1210. https://pmc.ncbi.nlm.nih.gov/articles/PMC12421110 · resumo: https://blogs.bmj.com/bjsm/?p=11751
2. Nielsen RO et al. *Excessive progression in weekly running distance and risk of running-related injuries.* JOSPT 2014. https://vbn.aau.dk/da/publications/excessive-progression-in-weekly-running-distance-and-risk-of-runn
3. Silbernagel KG, Thomeé R, Eriksson BI, Karlsson J. *Continued sports activity, using a pain-monitoring model, during rehabilitation in patients with Achilles tendinopathy.* Am J Sports Med 2007. Resumo do modelo: https://runnersconnect.net/returning-from-running-injury/
4. Patellofemoral Pain: Guidelines from the American Physical Therapy Association (AAFP, 2020). https://www.aafp.org/pubs/afp/issues/2020/1001/p442
5. Revisão de carga e dor patelofemoral em corredores (J Athl Train, 2020). https://pmc.ncbi.nlm.nih.gov/articles/PMC7740062
6. Orientações de treinadores para treinos perdidos: https://www.outsideonline.com/running/training/marathon/how-to-adjust-your-training-schedule-for-conflicts-and-injury/ · https://trainright.com/missed-workouts-guide-to-adjusting-training/
7. ACSM Expert Consensus Statement on Exertional Heat Illness (2023). https://khsaa.org/common_documents/Sports%20Medicine/EHIPositionStatement//B-ACSM%20EHI%20Consensus%20Statement%202023.pdf
