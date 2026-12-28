# Discovery: integração com o Apple Health

> Status: **proposta para discussão**. Este documento não altera código de produção.
> Data: 28/12/2026 · Escopo: iOS 18+, Swift 6, SwiftUI, SwiftData.

## Resumo (TL;DR)

- **Viável.** O HealthKit permite que o Ritmo seja avisado quando um treino de corrida (`HKWorkout` com `HKWorkoutActivityType.running`) for salvo no Saúde, venha ele do Apple Watch, do app Fitness, do Strava, do Nike Run Club etc.
- **Mecanismo recomendado:** `HKObserverQuery` + `enableBackgroundDelivery(for:frequency:)` para *acordar* o app, e `HKAnchoredObjectQuery` com `HKQueryAnchor` persistido para buscar **só o que mudou** (inclusões e exclusões). Sempre complementar com uma sincronização ao abrir o app, porque a entrega em segundo plano **não é garantida**.
- **Casamento treino ↔ sessão do plano:** algoritmo puro e testável (`WorkoutMatcher`) que prioriza a sessão pendente do mesmo dia e depois a próxima pendente na ordem do plano dentro de uma janela curta, com tolerância de duração. Alta confiança → conclui automaticamente (com desfazer). Baixa confiança → pede confirmação.
- **Modelo de dados:** campos opcionais novos em `TrainingRecord` (origem, UUID do treino no Saúde, duração/distância reais) e um novo modelo `HealthWorkoutImport` como "livro-razão" de importações (deduplicação por UUID, treinos sem sessão, exclusões). Migração leve do SwiftData, introduzindo `VersionedSchema` desde já.
- **Esforço estimado:** ~9–12 dias de desenvolvimento para um MVP robusto (fases 0–3), mais ~3–5 dias para refinamentos (fase 4).

---

## 1. Objetivo e histórias de usuário

**Objetivo:** o usuário não deveria precisar abrir o Ritmo e marcar "Concluído" depois de correr com o relógio. Quando uma corrida termina e é gravada no Saúde, o Ritmo deve reconhecê-la e marcar a sessão correspondente do plano como concluída, guardando os dados reais (duração, distância, ritmo).

Histórias de usuário:

1. **Como corredor com Apple Watch**, quero que, ao terminar uma corrida no app Exercício, o treino do dia apareça como concluído no Ritmo sem eu fazer nada.
2. **Como usuário do Strava/Nike Run Club**, quero que corridas gravadas nesses apps (e enviadas ao Saúde) também contem.
3. **Como usuário**, quero ver, no detalhe da sessão, quanto eu realmente corri (duração, distância, ritmo médio) comparado com o prescrito.
4. **Como usuário que correu em outro dia**, quero que a corrida conte para a próxima sessão pendente (reagendando-a), ou ser perguntado para qual sessão ela vale.
5. **Como usuário**, quero poder desfazer uma importação errada e marcar uma corrida como "não é treino do plano".
6. **Como usuário preocupado com privacidade**, quero entender exatamente o que o app lê, poder desligar a integração em **Ajustes** e saber que meus dados não saem do aparelho.
7. **Como usuário que apagou um treino no Saúde**, espero que o Ritmo deixe de considerá-lo.

Fora de escopo (por ora): escrever treinos no Saúde, rotas/mapa, frequência cardíaca, app para Apple Watch, guiar o treino intervalado no relógio (ver "Ideias futuras").

## 2. Como o HealthKit entrega eventos de treino

### 2.1 Peças da API

| Peça | Papel no Ritmo |
| --- | --- |
| `HKWorkout` / `HKWorkoutType` | Amostra que resume uma atividade: início, fim, duração, tipo de atividade, estatísticas e metadados. Todos os treinos usam o mesmo tipo (`HKObjectType.workoutType()`). |
| `HKWorkoutActivityType.running` | Filtro principal. (`.walking` é uma questão em aberto — ver §3.6.) |
| `HKObserverQuery` | Query de longa duração que avisa **que** algo mudou (inclusão ou exclusão), mas **não diz o quê**. |
| `HKHealthStore.enableBackgroundDelivery(for:frequency:)` | Registra o app para ser acordado em segundo plano quando o tipo observado mudar. |
| `HKAnchoredObjectQuery` / `HKAnchoredObjectQueryDescriptor` | Retorna amostras novas **e** `HKDeletedObject`s desde um `HKQueryAnchor`. A versão `Descriptor` (iOS 15.4+) tem API `async`. |
| `HKQueryAnchor` | Marca até onde já sincronizamos. É `NSSecureCoding`, então pode ser arquivado em `Data` e persistido. |
| `HKWorkout.statistics(for:)` | Distância total via `HKQuantityType(.distanceWalkingRunning)`. O antigo `totalDistance` está marcado como *deprecated* em favor deste método. |
| `HKMetadataKeyIndoorWorkout` | Indica corrida em esteira (distância tende a ser menos confiável). |
| `sourceRevision.source` | App/dispositivo de origem (Watch, Strava…) — útil para deduplicar cópias e para exibir "via Apple Watch". |

### 2.2 Primeiro plano vs. segundo plano

- **Primeiro plano:** uma `HKObserverQuery` executada com `healthStore.execute(_:)` chama o *update handler* sempre que um treino é salvo ou apagado. Na prática, como o usuário quase nunca está com o Ritmo aberto quando termina a corrida, o caso importante é o segundo plano.
- **Segundo plano:** com a capability HealthKit + o entitlement `com.apple.developer.healthkit.background-delivery` (obrigatório desde iOS 15; sem ele `enableBackgroundDelivery` falha com `errorAuthorizationDenied`), o sistema **acorda ou lança o app** quando outro processo salva/apaga amostras do tipo observado.
- **App encerrado (killed):** o HealthKit pode lançar o app em segundo plano. Por isso as observer queries **precisam ser criadas em `application(_:didFinishLaunchingWithOptions:)`** — assim existem antes de o HealthKit entregar a atualização. Como o Ritmo usa o ciclo de vida SwiftUI (`@main struct RitmoApp: App`), será preciso um `@UIApplicationDelegateAdaptor`.
  - Observação: se o usuário forçar o encerramento pelo seletor de apps, o iOS em geral trata isso como "o usuário não quer este app rodando" e o comportamento de relançamento em segundo plano não é garantido. Não há documentação explícita da Apple para HealthKit nesse cenário; tratar como **não confiável** e cobrir com a sincronização ao abrir o app.
- **Frequência:** `HKUpdateFrequency` (`.immediate`, `.hourly`, `.daily`, `.weekly`). O sistema acorda o app **no máximo** uma vez por período, e alguns tipos têm teto de `.hourly` (ex.: `stepCount` no iOS). Para treinos no iPhone, pedir `.immediate`; na prática a entrega pode atrasar (economia de bateria, modo de baixo consumo, aparelho bloqueado).
- **Completion handler:** depois de processar, o app **deve** chamar o `completionHandler` da observer query. Se não chamar, o HealthKit tenta de novo com *backoff* e, **após três falhas, para de enviar atualizações em segundo plano**. Regra de ouro: chamar sempre, inclusive em caso de erro.
- **Aparelho bloqueado:** o banco do Saúde é criptografado com o aparelho bloqueado; leituras em segundo plano podem falhar com `HKError.errorDatabaseInaccessible`. Nesse caso: chamar o completion handler, **não** avançar o anchor e deixar para a próxima entrega ou para a abertura do app.
- **Simulador:** consultas em segundo plano (*background server queries*) **não são suportadas no Simulador** — é obrigatório testar a entrega em segundo plano num aparelho.

### 2.3 Confiabilidade — conclusão

A entrega em segundo plano é um **acelerador**, não a fonte da verdade. O desenho tem que ser:

1. **Idempotente** — processar o mesmo treino duas vezes não pode duplicar nada (deduplicação por `HKWorkout.uuid`).
2. **Incremental** — anchor persistido, avançado **só depois** de salvar o resultado no SwiftData (semântica *at-least-once*).
3. **Com reconciliação** — sincronizar também quando o app vai para o primeiro plano (`scenePhase == .active`) e em "puxar para atualizar".

### 2.4 Permissões e o que o app *não* consegue saber

- A autorização é por tipo de dado. Vamos pedir **somente leitura** de `workoutType()` e `distanceWalkingRunning` (talvez `activeEnergyBurned` no futuro). Não pedimos escrita.
- **O app não consegue saber se o usuário negou a leitura**: se negou, as queries simplesmente retornam vazio. A UI precisa lidar com "nenhuma corrida encontrada" sem acusar erro, e oferecer o caminho para revisar as permissões (Ajustes do iOS → Saúde → Acesso a Dados → Ritmo).
- O usuário pode conceder acesso a só uma janela recente do histórico; dá para descobrir a data mais antiga autorizada por tipo, mas não diferenciar "acesso total" de "negado".
- `HKHealthStore.isHealthDataAvailable()` deve ser checado antes de tudo (iPad antigo, por exemplo, pode não ter Saúde).

## 3. Estratégia de casamento (treino do Saúde → sessão do plano)

### 3.1 O que sabemos do plano hoje

- 24 semanas, **3 sessões por semana**, datas padrão seg/qua/sex (`ProgramSchedule.defaultDayOffsets`), início em `2026-11-30`.
- As sessões têm prescrição **em minutos** (aquecimento + blocos corrida/caminhada + desaquecimento) — não há distância prescrita. `TrainingSession.totalMinutes` já calcula a faixa total (ex.: 26–27 min).
- **Semanas 9 a 24 ainda não têm prescrição** (`intervals` vazio, `totalMinutes == nil`). O matcher precisa funcionar sem tolerância de duração nesses casos.
- Regras existentes que devem ser respeitadas: resultado só pode ser registrado em sessões de hoje ou anteriores (`canRecordResult`); reagendar mantém o `sessionId`; existe no máximo um `TrainingRecord` por `sessionId` (`@Attribute(.unique)`).

### 3.2 Pré-filtro do treino

Um `HKWorkout` vira candidato se:

1. `workoutActivityType == .running` (ver §3.6 sobre `.walking`);
2. termina **depois do início do programa** (`plan.startDay`) e não está no futuro;
3. dura pelo menos um mínimo (sugestão: **10 min**) — descarta testes/gravações acidentais;
4. não é cópia de um treino já conhecido (ver §3.5).

### 3.3 Escolha da sessão

Para cada treino candidato (dia do treino = `startOfDay(workout.endDate)` no `Calendar.ritmo`):

1. **Mesmo dia:** se houver sessão **pendente** com `date` no mesmo dia → candidata principal.
2. **Senão, próxima na ordem do plano:** a primeira sessão pendente na ordem do programa (semana, número da sessão) cuja data esteja numa janela de **−3 a +3 dias** do treino.
   - Se a sessão escolhida estiver no **futuro** em relação ao treino (ex.: correu na terça, sessão era quarta), ela é **reagendada** para o dia do treino e concluída — reutilizando `TrainingRecorder.reschedule`.
   - Se estiver no passado (sessão atrasada), é concluída e reagendada para o dia real do treino, de modo que o calendário mostre a verdade.
   - Preferir a ordem do plano (e não a data mais próxima) porque o programa é **progressivo**: não faz sentido "pular" a sessão 2 e concluir a 3.
3. **Nenhuma sessão na janela →** treino fica como **"corrida avulsa"** (não casado), visível numa lista para o usuário atribuir manualmente ou ignorar.

Sessões com status `completed` ou `skipped` **nunca** são sobrescritas automaticamente: a ação manual do usuário sempre vence.

### 3.4 Tolerância e confiança

Quando a sessão tem `totalMinutes` (semanas 1–8):

| Duração real vs. limite inferior prescrito | Confiança | Ação |
| --- | --- | --- |
| ≥ 80% | Alta | Concluir automaticamente |
| 50%–80% | Média | Pedir confirmação ("Parece um treino parcial") |
| < 50% | Baixa | Corrida avulsa (sugestão de atribuição) |

Sem prescrição (semanas 9–24): mesmo dia → alta; janela ±3 dias → média.

Não há teto de duração: correr mais que o prescrito ainda conclui a sessão. A distância **não** entra na decisão (o plano não prescreve distância), só é armazenada e exibida. Quando o plano ganhar metas de distância/ritmo (ex.: 5 km a 13 km/h ≈ 4:37 min/km), a tolerância pode passar a considerá-las.

**Auto‑completar vs. confirmação:** recomendação para o MVP:

- Alta confiança → conclui automaticamente e mostra um aviso no app ("Corrida de 32 min importada do Saúde · Desfazer"). Opcionalmente uma notificação local ("Treino concluído: Semana 3 · Sessão 2").
- Média confiança → fica em "Corridas para revisar" com botões **Confirmar** / **Escolher outra sessão** / **Ignorar**.
- Um ajuste "Concluir automaticamente" (padrão ligado) em **Ajustes** permite que usuários mais cautelosos confirmem tudo.

### 3.5 Várias corridas no mesmo dia e deduplicação

- **Deduplicação primária:** `HKWorkout.uuid` gravado em `HealthWorkoutImport` com `@Attribute(.unique)`. Reprocessar o mesmo treino é *no-op*.
- **Cópias de outros apps:** é comum o Watch gravar a corrida e o Strava (ou outro app) também gravar uma cópia no Saúde. São UUIDs diferentes para a **mesma** corrida. Regra: se dois treinos se sobrepõem em mais de 50% do intervalo de tempo, são a mesma corrida; mantém-se o primeiro importado (ou prioriza-se a fonte Apple Watch) e o outro é marcado como `duplicate`.
- **Corrida pausada/fracionada:** dois treinos no mesmo dia com intervalo < 15 min entre o fim de um e o início do outro podem ser somados para avaliar a tolerância (questão em aberto).
- **Duas corridas distintas no mesmo dia:** a primeira conclui a sessão do dia; a segunda **não** avança automaticamente para a próxima sessão (evita "adiantar" o plano sem querer) — vira corrida avulsa, com sugestão de atribuição.

### 3.6 Caminhada e esteira

- As semanas 1–5 são majoritariamente caminhada intercalada com corrida. Muitos usuários vão gravar isso no relógio como **"Caminhada ao ar livre"**. Proposta: aceitar `.walking` **apenas como confiança média** (sempre pede confirmação) e só nas semanas com blocos de caminhada — decisão do PO.
- Esteira (`HKMetadataKeyIndoorWorkout == true`): casar normalmente, mas exibir a distância com ressalva.

### 3.7 Exclusões no Saúde

A `HKAnchoredObjectQuery` entrega `HKDeletedObject` (só com o UUID). Os objetos apagados são temporários no banco do Saúde — por isso o anchor + entrega em segundo plano são importantes para não perdê-los.

- Se o treino apagado concluiu automaticamente uma sessão e o usuário **não** mexeu manualmente nela depois (`record.updatedAt == import.appliedAt`): voltar a sessão para pendente (reaproveitando a lógica de `removeRecord`) e avisar.
- Se o usuário editou manualmente depois: manter o status, apenas desvincular os dados do Saúde.
- Corrida avulsa apagada: remover da lista.

## 4. Mudanças propostas no modelo de dados

### 4.1 `TrainingRecord` (campos novos, todos opcionais ou com padrão)

```swift
enum RecordSource: String, Codable, Sendable {
    case manual
    case health
}

@Model
final class TrainingRecord {
    var id: UUID
    @Attribute(.unique) var sessionId: String
    var scheduledDate: Date
    var completedDate: Date?
    var status: TrainingStatus
    var updatedAt: Date

    // Novos (V2)
    var source: RecordSource = RecordSource.manual
    var healthWorkoutId: UUID?
    var actualDuration: TimeInterval?   // segundos
    var actualDistance: Double?         // metros
    // ritmo médio é derivado: actualDuration / (actualDistance / 1000)
}
```

Notas:

- `completedDate` passa a ser o **fim do treino** quando a origem for o Saúde (hoje `TrainingRecorder.complete` usa `now`).
- Não guardar o ritmo: é derivado (evita inconsistência).

### 4.2 Novo modelo `HealthWorkoutImport`

Livro-razão de tudo que veio do Saúde — necessário para deduplicação, corridas avulsas, exclusões e "ignorar".

```swift
@Model
final class HealthWorkoutImport {
    @Attribute(.unique) var workoutId: UUID     // HKWorkout.uuid
    var startDate: Date
    var endDate: Date
    var duration: TimeInterval
    var distance: Double?
    var activityType: String                    // "running" | "walking"
    var isIndoor: Bool
    var sourceName: String                      // ex.: "Apple Watch", "Strava"
    var sourceBundleId: String
    var state: ImportState                      // matched | needsReview | unmatched | ignored | duplicate | deleted
    var sessionId: String?                      // sessão casada (se houver)
    var appliedAt: Date?
}
```

### 4.3 Estado de sincronização

O `HKQueryAnchor` arquivado (`NSKeyedArchiver.archivedData(withRootObject:requiringSecureCoding: true)`) pode ficar em `UserDefaults` ou num modelo `HealthSyncState` de um registro só. Recomendo **SwiftData**, para o anchor e as importações serem salvos na mesma transação (`context.save()`), evitando anchor adiantado sem os dados correspondentes.

### 4.4 Migração SwiftData

- Adicionar propriedades **opcionais** ou **com valor padrão** e um modelo novo é migração **leve** (automática).
- Hoje o app usa `.modelContainer(for: TrainingRecord.self)` sem schema versionado. Recomendo, no PR que adicionar os campos:
  1. Declarar `SchemaV1` (`VersionedSchema`) idêntico ao modelo atual;
  2. Declarar `SchemaV2` com os campos novos + `HealthWorkoutImport`;
  3. `RitmoMigrationPlan: SchemaMigrationPlan` com `MigrationStage.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)`.
- Teste de migração: criar um store em disco com `SchemaV1`, abrir com `SchemaV2` + plano de migração e verificar que os registros persistem com `source == .manual`.
- Cuidado com enums em `#Predicate` (o SwiftData tem limitações para filtrar por enum Codable); se for preciso filtrar por `state`/`source`, considerar guardar o `rawValue` como `String`.
- **iCloud:** a diretriz 5.1.3(ii) da App Store proíbe guardar informação pessoal de saúde no iCloud. Se um dia o SwiftData for sincronizado via CloudKit, os campos vindos do Saúde precisarão ficar num store local separado.

## 5. Esboço de arquitetura

```
RitmoApp ──(@UIApplicationDelegateAdaptor)──► AppDelegate
                                                │ didFinishLaunching: se integração ligada
                                                ▼
                                         HealthSyncService (actor/@MainActor)
                                          │            │              │
                         HealthWorkoutProviding   WorkoutMatcher   TrainingRecorder
                          (protocolo; HealthKit     (puro, sem       (+ completeFromHealth)
                           real ou fake)            efeitos)              │
                                                                      ModelContext (SwiftData)
```

### 5.1 Componentes

- **`HealthWorkoutProviding` (protocolo):** isola o HealthKit. Implementação real `HealthKitWorkoutProvider`; `FakeWorkoutProvider` nos testes e previews.
- **`WorkoutSummary`:** struct `Sendable` com os dados que importam (uuid, datas, duração, distância, tipo, indoor, fonte). O resto do app nunca vê `HKWorkout`.
- **`WorkoutMatcher`:** função pura `(ProgramSchedule, [WorkoutSummary], imports existentes, hoje) -> [MatchDecision]`. É onde fica toda a regra da §3 e onde concentramos os testes.
- **`HealthSyncService`:** orquestra: busca mudanças desde o anchor → deduplica → chama o matcher → aplica decisões via `TrainingRecorder` → salva imports + anchor → retorna um resumo para a UI/notificação.
- **`TrainingRecorder`:** ganha `completeFromHealth(_:workout:)`, que reagenda se preciso, conclui com `completedDate = workout.endDate`, `source = .health` e os dados reais; e `revertHealthCompletion(sessionId:)` para exclusões.
- **`ModelContainer` compartilhado:** hoje o container nasce no modificador `.modelContainer(for:)` da cena. Num lançamento em segundo plano pode não haver cena, então o container deve ser criado uma vez (ex.: no `init` do `App` ou num singleton) e injetado tanto na cena quanto no `HealthSyncService`.

### 5.2 Trechos ilustrativos

Protocolo e modelo de transporte:

```swift
struct WorkoutSummary: Sendable, Hashable {
    let id: UUID
    let start: Date
    let end: Date
    let duration: TimeInterval
    let distanceMeters: Double?
    let kind: Kind
    let isIndoor: Bool
    let sourceName: String
    let sourceBundleId: String

    enum Kind: String, Sendable { case running, walking }
}

struct WorkoutChanges: Sendable {
    let added: [WorkoutSummary]
    let deletedIds: [UUID]
    let newAnchor: Data
}

protocol HealthWorkoutProviding: Sendable {
    var isAvailable: Bool { get }
    func requestAuthorization() async throws
    func changes(since anchor: Data?, from startDate: Date) async throws -> WorkoutChanges
    /// Registra observer query + background delivery. `onChange` deve chamar `done()` sempre.
    func startObserving(onChange: @escaping @Sendable (_ done: @escaping @Sendable () -> Void) -> Void) async throws
}
```

Busca incremental com `HKAnchoredObjectQueryDescriptor`:

```swift
func changes(since anchorData: Data?, from startDate: Date) async throws -> WorkoutChanges {
    let anchor = try anchorData.flatMap {
        try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0)
    }
    let types = NSCompoundPredicate(orPredicateWithSubpredicates: [
        HKQuery.predicateForWorkouts(with: .running),
        HKQuery.predicateForWorkouts(with: .walking),
    ])
    let since = HKQuery.predicateForSamples(withStart: startDate, end: nil)
    let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [types, since])

    let descriptor = HKAnchoredObjectQueryDescriptor(
        predicates: [.workout(predicate)],
        anchor: anchor
    )
    let result = try await descriptor.result(for: store)

    return WorkoutChanges(
        added: result.addedSamples.map(WorkoutSummary.init),
        deletedIds: result.deletedObjects.map(\.uuid),
        newAnchor: try NSKeyedArchiver.archivedData(
            withRootObject: result.newAnchor, requiringSecureCoding: true
        )
    )
}

extension WorkoutSummary {
    init(_ w: HKWorkout) {
        let distance = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?
            .sumQuantity()?.doubleValue(for: .meter())
        self.init(
            id: w.uuid, start: w.startDate, end: w.endDate, duration: w.duration,
            distanceMeters: distance,
            kind: w.workoutActivityType == .walking ? .walking : .running,
            isIndoor: (w.metadata?[HKMetadataKeyIndoorWorkout] as? Bool) ?? false,
            sourceName: w.sourceRevision.source.name,
            sourceBundleId: w.sourceRevision.source.bundleIdentifier
        )
    }
}
```

Observer + entrega em segundo plano:

```swift
func startObserving(onChange: @escaping @Sendable (@escaping @Sendable () -> Void) -> Void) async throws {
    let query = HKObserverQuery(sampleType: .workoutType(), predicate: nil) { _, completion, error in
        guard error == nil else { completion(); return }   // sempre chamar!
        onChange { completion() }
    }
    store.execute(query)
    try await store.enableBackgroundDelivery(for: .workoutType(), frequency: .immediate)
}
```

Orquestração (simplificada):

```swift
@MainActor
final class HealthSyncService {
    private let provider: HealthWorkoutProviding
    private let container: ModelContainer
    private let plan: TrainingPlan

    func sync(now: Date = .now) async {
        let context = container.mainContext
        do {
            let state = HealthSyncState.fetchOrCreate(in: context)
            let changes = try await provider.changes(since: state.anchor, from: plan.startDay(in: .ritmo))
            let records = try context.fetch(FetchDescriptor<TrainingRecord>())
            let schedule = ProgramSchedule(plan: plan, records: records)
            let imports = try context.fetch(FetchDescriptor<HealthWorkoutImport>())

            let decisions = WorkoutMatcher(schedule: schedule)
                .decide(added: changes.added, deleted: changes.deletedIds, known: imports, now: now)

            let recorder = TrainingRecorder(context: context, schedule: schedule)
            try decisions.apply(using: recorder, in: context)   // idempotente por workoutId
            state.anchor = changes.newAnchor                    // avança só junto com os dados
            try context.save()
        } catch {
            // errorDatabaseInaccessible (aparelho bloqueado) etc.: não avança o anchor; tenta na próxima.
        }
    }
}
```

Hook no ciclo de vida:

```swift
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        guard HealthSettings.isEnabled else { return true }
        Task { @MainActor in
            try? await AppServices.shared.healthProvider.startObserving { done in
                Task { @MainActor in
                    await AppServices.shared.healthSync.sync()
                    done()
                }
            }
        }
        return true
    }
}
```

Além disso, `sync()` é chamado quando `scenePhase` muda para `.active`.

### 5.3 Diagrama de sequência

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuário
    participant W as Apple Watch / Strava
    participant HK as HealthKit (Saúde)
    participant iOS as iOS
    participant App as Ritmo (AppDelegate)
    participant S as HealthSyncService
    participant M as WorkoutMatcher
    participant R as TrainingRecorder
    participant DB as SwiftData

    U->>W: Termina a corrida
    W->>HK: Salva HKWorkout (.running)
    HK->>iOS: Mudança em workoutType (background delivery)
    iOS->>App: Lança/acorda o app em segundo plano
    App->>HK: Registra HKObserverQuery (didFinishLaunching)
    HK-->>App: updateHandler(completion)
    App->>S: sync()
    S->>DB: Lê anchor + imports + records
    S->>HK: HKAnchoredObjectQuery(desde o anchor)
    alt Aparelho bloqueado
        HK-->>S: errorDatabaseInaccessible
        S-->>App: Não avança o anchor
    else Dados disponíveis
        HK-->>S: Treinos novos + HKDeletedObjects + novo anchor
        S->>M: decide(novos, apagados, conhecidos)
        M-->>S: [MatchDecision]
        S->>R: completeFromHealth / revertHealthCompletion
        R->>DB: Atualiza TrainingRecord
        S->>DB: Salva HealthWorkoutImport + anchor (mesmo save)
        S-->>U: Notificação local (opcional)
    end
    App->>HK: completion() — sempre
    Note over U,DB: Ao abrir o app (scenePhase .active) o mesmo sync() roda como reconciliação
```

## 6. Permissões, privacidade e UX

### 6.1 Configuração do projeto

- Capability **HealthKit** no target (gera o entitlement `com.apple.developer.healthkit`) + marcar **Background Delivery** (`com.apple.developer.healthkit.background-delivery = true`).
- O projeto usa `GENERATE_INFOPLIST_FILE = YES`, então as chaves entram como `INFOPLIST_KEY_NSHealthShareUsageDescription` nos build settings. **Sem essa chave, o app quebra ao pedir autorização.** Não precisamos de `NSHealthUpdateUsageDescription` (não escrevemos no Saúde).
- Exige Apple Developer Program pago para assinar com o entitlement em aparelho.

### 6.2 Fluxo sugerido

1. **Nunca pedir permissão na primeira abertura.** A integração começa desligada.
2. Em **Ajustes** (aba que está sendo criada em outro PR), uma seção "Apple Saúde" com o toggle **"Importar corridas do Saúde"**.
3. Ao ligar: tela explicativa (pré-permissão) → folha de permissões do sistema (`healthDataAccessRequest` do HealthKitUI ou `requestAuthorization`) → sincronização inicial desde o início do programa.
4. Como não dá para saber se a leitura foi negada, se a primeira sincronização não achar nada mostramos um estado neutro com ajuda.

### 6.3 Textos (pt-BR)

- **`NSHealthShareUsageDescription`:** "O Ritmo lê seus treinos de corrida no app Saúde para marcar automaticamente as sessões do seu plano como concluídas. Seus dados ficam apenas neste iPhone."
- **Seção em Ajustes:**
  - Título: "Apple Saúde"
  - Toggle: "Importar corridas do Saúde"
  - Rodapé: "Quando você terminar uma corrida no Apple Watch ou em apps como Strava, o Ritmo marca o treino do dia como concluído. Nada é enviado para fora do aparelho."
  - Toggle secundário: "Concluir automaticamente" — rodapé: "Desligado, o Ritmo pede sua confirmação antes de marcar cada treino."
  - Linha de status: "Última sincronização: hoje, 07:42"
- **Pré-permissão:** título "Conecte o Ritmo ao Saúde"; corpo "Vamos ler apenas seus treinos de corrida e caminhada e a distância percorrida. Você pode mudar isso a qualquer momento em Ajustes › Saúde › Acesso a Dados."; botões "Continuar" / "Agora não".
- **Aviso de importação:** "Corrida de 32 min importada do Saúde · Semana 3, Sessão 2" com botão "Desfazer".
- **Revisão:** "Encontramos uma corrida de 18 min em 12/01. Ela vale para a Semana 3, Sessão 2?" — "Confirmar" / "Escolher outra" / "Não é do plano".
- **Nada encontrado:** "Ainda não encontramos corridas. Se você já correu, confira se o Ritmo tem acesso em Ajustes › Saúde › Acesso a Dados › Ritmo."
- **Detalhe da sessão:** "Feito: 32 min · 4,1 km · 7:48 /km · via Apple Watch".

### 6.4 Regras de privacidade / App Review

- Uso só para fins de fitness, deixando isso claro na UI e no texto da App Store.
- Proibido usar dados do HealthKit para publicidade, vender, ou compartilhar com terceiros sem consentimento (diretriz 5.1.3 e "Protecting user privacy").
- **Política de privacidade obrigatória** para apps com HealthKit — hoje o projeto não tem; precisa existir antes de publicar.
- Não guardar dados de saúde no iCloud (5.1.3(ii)).
- Declarar "Health & Fitness" nos *App Privacy details* (rótulo de privacidade) mesmo sem sair do aparelho? Se os dados não saem do aparelho, não contam como "coletados" pelo critério da Apple — confirmar no envio.

## 7. Estratégia de testes

1. **Unitários (Swift Testing, `RitmoTests/`)** — o grosso:
   - `WorkoutMatcherTests`: mesmo dia; janela ±3 dias; sessão futura → reagenda; ordem do plano; tolerância 80%/50%; sem prescrição (semanas 9+); duas corridas no dia; sobreposição Watch+Strava; treino antes do início do programa; não sobrescrever `completed`/`skipped` manual; caminhada.
   - `HealthSyncServiceTests` com `FakeWorkoutProvider` + `ModelContainer` em memória (o padrão do `TestSupport.swift`): idempotência (mesmo lote duas vezes), anchor só avança após salvar, exclusão reverte sessão, erro de banco inacessível não avança anchor.
   - `TrainingRecorderTests`: `completeFromHealth` grava `completedDate = workout.end`, `source = .health`.
   - Teste de migração V1 → V2.
2. **Integração no Simulador:** o Simulador tem o app Saúde e aceita escrita via HealthKit. Um alvo/tela de debug (só em `DEBUG`) pode gravar `HKWorkout`s de exemplo (`HKWorkoutBuilder`) para validar autorização, anchored query e exclusões. Observer query em **primeiro plano** funciona; **background delivery não**.
3. **Aparelho real:** obrigatório para background delivery. Roteiro manual: gravar corrida curta no Watch com o Ritmo fechado; repetir com aparelho bloqueado; apagar o treino no Saúde; gravar via Strava; forçar encerramento do app.
4. **CI (GitHub Actions):** apenas os testes unitários; nada de HealthKit real no CI (o provider é injetado).

## 8. Riscos, perguntas em aberto e plano

### 8.1 Riscos

| Risco | Impacto | Mitigação |
| --- | --- | --- |
| Entrega em segundo plano atrasada/ausente | Usuário vê o treino como pendente por um tempo | Sync ao abrir o app; comunicação "pode levar alguns minutos" |
| Esquecer o `completionHandler` | HealthKit para de acordar o app após 3 falhas | Chamar em todos os caminhos; teste com fake |
| Falso positivo (caminhada com cachorro conta como treino) | Plano avança errado | Mínimo de 10 min, tolerância, `.walking` só com confirmação, Desfazer |
| Cópias de Watch + Strava | Treino duplicado | Dedupe por UUID + sobreposição de horário |
| Plano sem prescrição nas semanas 9–24 | Matching menos preciso | Confiança média fora do mesmo dia; revisar quando o JSON for completado |
| Migração SwiftData | Perda de histórico | `VersionedSchema` + teste de migração |
| App Review (política de privacidade, textos) | Rejeição | Política de privacidade e textos claros antes de enviar |
| Entitlement exige conta paga | Bloqueia testes em aparelho | Confirmar time/assinatura |
| Fuso horário/viagem | Treino cai no dia errado | Usar `Calendar.ritmo` e o `endDate` local; casos de teste |

### 8.2 Perguntas em aberto para o PO

1. **Auto-concluir ou sempre confirmar?** Recomendação: auto quando alta confiança, com Desfazer e um ajuste para desligar.
2. **Caminhadas** gravadas como "Caminhada" no relógio devem contar nas semanas de corrida/caminhada (1–5)?
3. **Correr em outro dia:** a corrida deve reagendar e concluir a próxima sessão pendente (janela de ±3 dias), ou só valer no dia exato?
4. **Treino parcial** (ex.: 15 de 29 min): conta como concluído, pede confirmação ou fica como avulso? Qual o percentual mínimo?
5. **Corridas avulsas** (sem sessão): queremos mostrá-las no calendário/Evolução ou só numa lista de revisão?
6. **Histórico:** importar corridas desde o início do programa (30/11/2026) na primeira conexão, ou só daqui para frente?
7. **Notificação local** ao importar: queremos? (exige outra permissão).
8. **Exclusão no Saúde:** reverter a sessão para pendente automaticamente é o comportamento esperado?
9. **Política de privacidade:** quem escreve/hospeda? O app vai para a App Store ou fica em uso pessoal/TestFlight?
10. As semanas 9–24 vão ganhar prescrição (incluindo metas de distância/ritmo, como 5 km a 13 km/h)? Isso muda a tolerância.

### 8.3 Plano de implementação em fases

| Fase | Entrega | Estimativa |
| --- | --- | --- |
| **0. Preparação** | `VersionedSchema` V1, `ModelContainer` compartilhado, `@UIApplicationDelegateAdaptor`, capability/entitlement/Info.plist | 1–1,5 dia |
| **1. Leitura + matcher (primeiro plano)** | `HealthWorkoutProviding` + implementação HealthKit, `WorkoutSummary`, `WorkoutMatcher` com testes, schema V2 + migração, `HealthSyncService` com anchor, sync ao abrir o app, toggle em Ajustes + pré-permissão | 4–5 dias |
| **2. Segundo plano + exclusões** | Observer query + background delivery, `HKDeletedObject` → reverter, tratamento de aparelho bloqueado, testes em aparelho | 2–3 dias |
| **3. UX de revisão** | Aviso com Desfazer, lista "Corridas para revisar", atribuição manual, dados reais no `SessionSheet`/`DayDetailCard` | 2–3 dias |
| **4. Refinamentos** | Dedupe por sobreposição (Watch+Strava), notificação local, `.walking`, indicadores na Evolução (distância/ritmo), política de privacidade | 3–5 dias |

Total MVP (fases 0–3): **~9–12 dias**. Recomendo um PR por fase, seguindo o git flow do projeto.

### 8.4 Ideias futuras

- App para Apple Watch que **guia** o intervalado (corre/caminha) com `HKWorkoutSession` e grava o treino já vinculado ao `sessionId` via metadado — elimina o matching heurístico.
- Ler frequência cardíaca e VO₂ máx para a tela de Evolução.
- Exportar treinos do Ritmo para o Saúde (exigiria permissão de escrita).

## Fontes

- HealthKit — [HKObserverQuery](https://developer.apple.com/documentation/healthkit/hkobserverquery)
- HealthKit — [Executing Observer Queries](https://developer.apple.com/documentation/healthkit/executing-observer-queries)
- HealthKit — [enableBackgroundDelivery(for:frequency:withCompletion:)](https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:))
- HealthKit — [HKUpdateFrequency](https://developer.apple.com/documentation/healthkit/hkupdatefrequency)
- Entitlements — [com.apple.developer.healthkit.background-delivery](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.healthkit.background-delivery)
- HealthKit — [HKAnchoredObjectQuery](https://developer.apple.com/documentation/healthkit/hkanchoredobjectquery) · [HKAnchoredObjectQueryDescriptor](https://developer.apple.com/documentation/healthkit/hkanchoredobjectquerydescriptor) · [HKQueryAnchor](https://developer.apple.com/documentation/healthkit/hkqueryanchor)
- HealthKit — [HKDeletedObject](https://developer.apple.com/documentation/healthkit/hkdeletedobject)
- HealthKit — [HKWorkout](https://developer.apple.com/documentation/healthkit/hkworkout) · [statistics(for:)](https://developer.apple.com/documentation/healthkit/hkworkout/statistics(for:)) · [totalDistance (deprecated)](https://developer.apple.com/documentation/healthkit/hkworkout/totaldistance) · [HKWorkoutActivityType](https://developer.apple.com/documentation/healthkit/hkworkoutactivitytype) · [HKMetadataKeyIndoorWorkout](https://developer.apple.com/documentation/healthkit/hkmetadatakeyindoorworkout)
- HealthKit — [HKWorkoutRoute](https://developer.apple.com/documentation/healthkit/hkworkoutroute)
- HealthKit — [Authorizing access to health data](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)
- HealthKit — [Protecting user privacy](https://developer.apple.com/documentation/healthkit/protecting-user-privacy)
- HealthKit — [authorizationStatus(for:)](https://developer.apple.com/documentation/healthkit/hkhealthstore/authorizationstatus(for:))
- HealthKit — [HKError.Code.errorDatabaseInaccessible](https://developer.apple.com/documentation/healthkit/hkerror/code/errordatabaseinaccessible)
- [App Store Review Guidelines — 5.1.3 Health and Health Research](https://developer.apple.com/app-store/review/guidelines/#health-and-health-research)
