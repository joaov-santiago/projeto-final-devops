# Projeto Final DevOps: QuickPizza + Observabilidade

**Disciplina:** DevOps Tools. **Professor:** Renato Sousa Botacim
**Integrantes:** João Vitor Santiago Rangel, Kauã Lisboa e Matheus Da Silva Rodrigues

Ambiente de "produção" em containers Docker: a aplicação **QuickPizza** ([grafana/quickpizza](https://github.com/grafana/quickpizza)) é monitorada por **cAdvisor + Prometheus + Grafana** (métricas) e por **Uptime Kuma + Discord** (disponibilidade e alertas). O comportamento sob carga foi avaliado com **Apache JMeter**.

## Arquitetura

```
QuickPizza :3333 ──► Uptime Kuma :3001 ──► Discord (webhook)
     │
cAdvisor :8080 ──► Prometheus :9090 ──► Grafana :3000
                                  ▲
                    JMeter (carga HTTP no QuickPizza)
```

| Serviço | Função | Porta |
|---|---|---|
| quickpizza | Aplicação web (limite **1 CPU / 2 GB**), endpoints `/health` e `/metrics` | 3333 |
| cadvisor | Exporta métricas de CPU, memória e rede de cada container | 8080 |
| prometheus | Coleta e armazena as métricas (`prometheus/prometheus.yml`) | 9090 |
| grafana | Dashboards; datasource Prometheus provisionado automaticamente | 3000 |
| uptime-kuma | Monitor HTTP(s) e notificações no Discord | 3001 |

Todos os serviços usam a rede Docker `monitoring`, volumes persistentes (`prometheus_data`, `grafana_data`, `kuma_data`) e `restart: unless-stopped`.

## Estrutura do repositório

```
app/                  código do QuickPizza + Dockerfile (multi-stage)
prometheus/           prometheus.yml (alvos e intervalos de coleta)
grafana/              provisioning do datasource + dashboards/quickpizza.json
jmeter/               plano de teste quickpizza.jmx
scripts/              atalhos para os cenários de teste
docs/evidencias/      capturas de tela
docker-compose.yml    orquestração de todos os serviços
.env.example          variáveis de ambiente (sem segredos)
```

## Pré-requisitos

- Docker e Docker Compose v2 (ou GitHub Codespaces)
- Java 11+ e Apache JMeter 5.6.3 (instalados por `scripts/install-jmeter.sh`)

## Como executar

```bash
cp .env.example .env            # ajuste a senha do Grafana
docker compose up -d --build
docker compose ps
curl -i localhost:3333/health   # deve responder HTTP 200
```

Acessos: QuickPizza `:3333` · Grafana `:3000` · Prometheus `:9090` · Uptime Kuma `:3001` · cAdvisor `:8080`. No Codespaces, use a aba **Ports**.

### Decisões e problemas encontrados

- **Endpoint `/health`:** o QuickPizza original expõe apenas `/healthz` e `/ready`. Foi adicionada a rota `/health` (alias de `/healthz`) em `app/pkg/http/http.go` para atender ao checklist.
- **cAdvisor sem métricas por container:** no Codespaces o Docker usava o *containerd image store* (`overlayfs`), e o cAdvisor não conseguia identificar a camada de escrita dos containers (erro `failed to identify the read-write layer ID`). A solução foi desativar o recurso criando `/etc/docker/daemon.json` com `{ "features": { "containerd-snapshotter": false } }` e reiniciando o Docker, o que devolveu o driver `overlay2`.

## Prometheus

`prometheus/prometheus.yml` define três alvos: o próprio Prometheus, o **cAdvisor** (coleta a cada 5 s) e o **QuickPizza** (`/metrics`, a cada 15 s). Todos aparecem como **UP** em *Status → Targets*.

## Dashboard do Grafana

Dashboard criado pela equipe (`grafana/dashboards/quickpizza.json`), com datasource Prometheus provisionado em `grafana/provisioning/datasources/`.

| Painel | Query (PromQL) | Interpretação |
|---|---|---|
| CPU (%) | `sum(rate(container_cpu_usage_seconds_total{name="quickpizza"}[1m])) * 100` | A métrica é um contador acumulado de CPU-segundos; `rate()` calcula o consumo por segundo na janela de 1 min. Como o limite é 1 CPU, 100% equivale ao teto. |
| Memória | `container_memory_working_set_bytes{name="quickpizza"}` | Memória realmente em uso pelo container (a que conta para o OOM killer). |
| Limite de memória | `container_spec_memory_limit_bytes{name="quickpizza"}` | Limite de 2 GiB definido no Compose. É exibido em um eixo secundário (à direita) para que a variação do uso real, na ordem de MiB, continue visível no gráfico. |
| Rede entrada | `sum(rate(container_network_receive_bytes_total{name="quickpizza"}[1m]))` | Bytes recebidos por segundo. |
| Rede saída | `sum(rate(container_network_transmit_bytes_total{name="quickpizza"}[1m]))` | Bytes enviados por segundo. |
| Uptime | `time() - container_start_time_seconds{name="quickpizza"}` | Tempo desde o início do container; zera quando ele reinicia. |
| Status | `up{job="quickpizza"}` | Métrica automática do Prometheus: 1 se a coleta funcionou, 0 se falhou. Mapeada para UP/DOWN. |

![Dashboard](docs/evidencias/01-dashboard-grafana.png)

## Uptime Kuma

Monitor **HTTP(s)** configurado para a aplicação:

| Parâmetro | Valor |
|---|---|
| URL | `http://quickpizza:3333/health` (nome do serviço na rede Docker) |
| Intervalo de verificação | 20 s |
| Novas tentativas | 1 (intervalo de 20 s) |
| Timeout da requisição | 10 s |

Duas notificações Discord foram cadastradas e marcadas como padrão: a do webhook fornecido pelo professor e a de um webhook próprio, criado para que a equipe pudesse visualizar as mensagens. O webhook é informado apenas na interface do Uptime Kuma e **não consta no repositório**. As capturas do Discord foram feitas no canal do webhook próprio.

![Monitor](docs/evidencias/02-monitor-uptime-kuma.png)
![Configuração do monitor](docs/evidencias/02-kuma-monitor-config.png)

## Cenários de teste

```bash
bash scripts/cenario1-indisponibilidade.sh   # docker compose stop quickpizza
bash scripts/cenario2-recuperacao.sh         # docker compose start quickpizza
bash scripts/install-jmeter.sh               # uma vez
bash scripts/run-loadtest.sh                 # cenário 3
```

> **Nota sobre as evidências:** os cenários 1 e 2 foram executados em duas ocasiões. As capturas do Uptime Kuma e do Discord são da primeira execução (28/11, com DOWN por volta das 20:39 e UP por volta das 20:44). Depois, o ambiente foi migrado para um novo Codespace, o que recria os volumes do Docker e apaga os dados do Uptime Kuma, e as capturas do **Grafana** foram refeitas em uma nova execução, em 30/11 (DOWN por volta das 20:15, UP por volta das 20:17 e teste de carga por volta das 20:19, horário de Brasília), já com o dashboard final. Por isso os horários dos gráficos do Grafana diferem dos do Kuma e do Discord.

### Cenário 1: indisponibilidade

O container da aplicação foi parado. O Uptime Kuma passou pelo estado intermediário (tentativa extra, em laranja) e registrou **DOWN às 20:39:41** com a mensagem `timeout of 10000ms exceeded`. O alerta chegou ao Discord no mesmo minuto, e o incidente ficou registrado no histórico de eventos. No Grafana, o painel de status mudou para **DOWN** e as séries de CPU, memória e rede deixaram de receber dados. A detecção levou cerca de 30 segundos, o que é coerente com a configuração (intervalo de 20 s, 1 nova tentativa e timeout de 10 s).

![Discord](docs/evidencias/03-cenario1-discord.png)
![Kuma](docs/evidencias/03-cenario1-kuma.png)
![Grafana](docs/evidencias/03-cenario1-grafana.png)

### Cenário 2: recuperação

O container foi iniciado novamente. O Uptime Kuma registrou **UP às 20:44:53** (resposta de 3 ms) e enviou a notificação de recuperação ao Discord. O histórico mostra a transição DOWN → UP, com cerca de 5 minutos de indisponibilidade no total. No Grafana, o uptime do container foi **zerado e voltou a crescer**, e as métricas de CPU, memória e rede retomaram.

![Discord](docs/evidencias/04-cenario2-discord.png)
![Kuma](docs/evidencias/04-cenario2-kuma.png)
![Grafana](docs/evidencias/04-cenario2-grafana.png)

### Cenário 3: teste de carga com Apache JMeter

**Plano de teste** (`jmeter/quickpizza.jmx`): 150 usuários virtuais (threads), ramp-up de 30 s e 10 repetições por usuário, cada uma com duas requisições HTTP (`GET /` e `GET /health`), totalizando **3.000 requisições**.

**Resultado (relatório do JMeter, execução mais recente, 30/11):**

| Métrica | Total | GET / | GET /health |
|---|---|---|---|
| Requisições | 3.000 | 1.500 | 1.500 |
| Erros | 0 (0,00%) | 0 | 0 |
| Tempo médio | 1,64 ms | 1,83 ms | 1,45 ms |
| Mediana | 1 ms | 1 ms | 1 ms |
| Percentil 90 | 3 ms | 3 ms | 2,90 ms |
| Percentil 95 | 4 ms | 4 ms | 3 ms |
| Percentil 99 | 6 ms | 6,99 ms | 6 ms |
| Máximo | 73 ms | 73 ms | 15 ms |
| Vazão | 101,42 req/s | 50,71 req/s | 50,84 req/s |
| APDEX | 1,000 | 1,000 | 1,000 |

O teste foi executado em quatro ocasiões (duas em 28/11 e duas em 30/11), sempre com o mesmo plano, e os resultados foram equivalentes: nenhum erro em nenhuma execução, média entre 1,36 ms e 1,64 ms, máximo entre 73 ms e 124 ms e vazão em torno de 101 a 102 req/s. A tabela acima corresponde à execução mais recente (30/11, por volta das 20:19 no horário de Brasília), cujo relatório está na captura abaixo; as capturas das execuções de 28/11 também estão na pasta de evidências.

![Resultado do JMeter](docs/evidencias/05-jmeter-statistics.png)

**Comportamento observado no Grafana durante a carga** (execução de 30/11, por volta das 20:19):

- **CPU:** subiu de praticamente 0% para um pico de cerca de **2,5% de 1 CPU**, muito longe do limite de 100%.
- **Memória:** passou de cerca de **10 MiB** (valor logo após a reinicialização do cenário 2) para cerca de **12 MiB**, o que representa bem menos de 1% do limite de 2 GiB. Parte desse aumento se deve ao reaquecimento da aplicação após a reinicialização.
- **Rede:** o tráfego de saída chegou a cerca de **96 KiB/s** e o de entrada a cerca de **25 KiB/s**, compatível com respostas maiores do que as requisições.

![Grafana durante a carga](docs/evidencias/05-jmeter-grafana-carga.png)

**Comportamento do Uptime Kuma** (captura da execução de 28/11): o monitor permaneceu **UP** durante todo o teste. O tempo de resposta do monitor teve apenas um pico pontual de cerca de 16 ms, sem nenhum evento de indisponibilidade.

![Kuma durante a carga](docs/evidencias/05-jmeter-kuma-1.png)

#### Análise dos resultados

1. **Tempo de resposta:** os tempos ficaram muito baixos e estáveis (média de 1,64 ms e percentil 95 de 4 ms). O máximo de 73 ms ocorreu em `GET /` (82 ms, 84 ms e 124 ms nas execuções anteriores) e é um caso isolado, provavelmente associado ao início do teste, quando as conexões e o primeiro carregamento da página ainda estavam sendo estabelecidos. Como o `/health` ficou em no máximo 15 ms, a rota principal, que serve o frontend, é um pouco mais pesada.
2. **Erros HTTP:** nenhum em todas as execuções. As 3.000 requisições de cada teste retornaram com sucesso, e a tabela de erros do relatório está vazia.
3. **Disponibilidade:** a aplicação não ficou indisponível em nenhum momento do teste.
4. **Uso de recursos:** com 150 usuários simultâneos, a CPU atingiu cerca de 2,5% do limite de 1 CPU, e a memória chegou a cerca de 12 MiB, bem menos de 1% do limite de 2 GiB. A aplicação tem folga ampla para essa carga, e o limite de recursos não foi um fator limitante. Isso é esperado, já que o QuickPizza é uma aplicação leve em Go, que atende requisições simples em poucos milissegundos.
5. **Repetibilidade:** as quatro execuções, feitas em ocasiões e ambientes (Codespaces) diferentes, produziram picos semelhantes de CPU e rede e resultados de tempo de resposta equivalentes, o que indica um comportamento estável.
6. **Limitações do ambiente:** o JMeter foi executado no mesmo Codespace da aplicação, então os dois disputam CPU, o que pode influenciar levemente as medições. Além disso, a CPU é calculada com `rate()` em janela de 1 minuto, o que suaviza picos curtos: o consumo instantâneo pode ter sido um pouco maior que o exibido.
7. **Conclusão:** com 150 usuários, o ambiente não apresentou degradação, nem erros, nem indisponibilidade. Para observar saturação seria necessário aumentar bastante a carga ou reduzir os limites de recursos do container.

## Evidências

Todas as capturas estão em `docs/evidencias/`. O webhook do Discord não aparece em nenhuma delas.

| Arquivo | Conteúdo |
|---|---|
| `01-dashboard-grafana.png` | Dashboard completo |
| `02-monitor-uptime-kuma.png`, `02-kuma-monitor-config.png` | Monitor HTTP configurado |
| `03-cenario1-discord.png`, `03-cenario1-kuma.png`, `03-cenario1-grafana.png` | Cenário 1: indisponibilidade |
| `04-cenario2-discord.png`, `04-cenario2-kuma.png`, `04-cenario2-grafana.png` | Cenário 2: recuperação |
| `05-jmeter-plano.png` | Configuração do plano no JMeter |
| `05-jmeter-statistics.png` | Resultado da execução do teste |
| `05-jmeter-grafana-carga.png` | Gráficos do Grafana durante a carga |
| `05-jmeter-kuma-1.png` | Uptime Kuma durante a carga |
| `06-prometheus-targets.png` | Alvos do Prometheus em UP |
| `07-docker-compose-ps.png` | Serviços em execução |

## Segurança

O webhook do Discord e a senha do Grafana não são versionados. O `.env` está no `.gitignore`, e o repositório contém apenas o `.env.example`.
