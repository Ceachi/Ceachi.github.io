---
title: "Folosirea DSPy pentru a căuta prompturi mai bune"
date: 2026-12-12 10:00:00+0200
excerpt: "În loc să ajustezi un prompt de mână, îi dai lui DSPy un program, date și o metrică și îl lași să caute. Trei optimizatoare pe 77 de intenții bancare, costul lor și locul rezultatului într-un agent."
ref: dspy-prompt-search
categories: [Large Language Models]
tags: [dspy, prompt-optimization, llm]
header:
  teaser: posts/dspy-prompt-search/thumbnail.svg
notebook: notebooks/dspy-prompt-search.ro.ipynb
colab: https://colab.research.google.com/github/Ceachi/Ceachi.github.io/blob/main/notebooks/dspy-prompt-search.ro.ipynb
---

{% include custom/notebook-badges.html %}

{% raw %}
<div class="notice--info" markdown="1">
**Pe scurt**

- **Într-un agent:** routerul care trimite fiecare mesaj al clientului la handlerul potrivit e un prompt printre
  altele. Notebook-ul îmbunătățește acest pas; aceiași trei pași se potrivesc și celorlalte prompturi ale agentului.
- **Problema:** într-o aplicație, promptul e un text scris de mână, ajustat prin încercări, fără o cifră care să spună
  dacă o schimbare l-a făcut mai bun.
- **[DSPy](https://dspy.ai/)** descrie fiecare apel la un model de limbaj ca pe un mic program (intrări, ieșiri, un
  modul) și scrie singur promptul. Cu exemple etichetate și o metrică, un optimizator caută instrucțiunea și
  exemplele din prompt; ponderile modelului nu se schimbă. DSPy e necesar pentru căutare; aplicația îl poate păstra
  sau poate trimite promptul găsit cu orice client.
- **Trei pași:** *pregătirea* (un pas cu intrare și ieșire clare, exemple etichetate, împărțite în seturi de
  antrenare, validare, selecție și test, o metrică și regula care va alege câștigătorul), *căutarea*
  (optimizatoarele încearcă prompturi pe antrenare și validare; regula alege pe setul de selecție, față de promptul
  de pornire), *livrarea* (alegerea e verificată o dată pe test, salvată, pusă în aplicație, cu DSPy sau ca prompt
  simplu, și evaluată din nou acolo).
- **Aici:** 77 de intenții bancare și trei căutări,
  [BootstrapFewShotWithRandomSearch](https://dspy.ai/current/api/optimizers/BootstrapFewShotWithRandomSearch/),
  [MIPROv2](https://dspy.ai/current/api/optimizers/MIPROv2/) (și fără exemple) și [GEPA](https://dspy.ai/current/api/optimizers/GEPA/overview/), comparate
  pe aceleași 2.580 de mesaje de test, cu costul fiecărui pas.
- **Rezultat:** nicio căutare nu a depășit clar promptul de pornire pe setul de selecție, așa că regula l-a păstrat:
  76,6% pe test. GEPA a fost cel mai aproape (78,0% pe test, *p* = 0,019, peste pragul de 0,0125 cerut de regulă), cu
  un prompt care costă de 1,7 ori mai mult pe mesaj. Rularea a costat 8,45 \$.
</div>

Notebook-ul acesta e o referință pentru DSPy: unde stă într-un agent pasul pe care îl îmbunătățește, problema pe care
o rezolvă, ideile pe care e construit și cei trei pași de la o sarcină la o aplicație (pregătire, căutare, livrare),
fiecare făcut pe o sarcină reală, cu codul, rezultatele și costul lui, până la folosirea rezultatului fără DSPy și
evaluarea lui acolo unde rulează.

## Unde stă pasul într-un agent

Sistemele agentice, oricare ar fi furnizorul modelului sau framework-ul, au aceleași piese: un model care poate apela
unelte (căutare, baze de date, API-uri), o memorie sau o stare și cod în jurul lor. Unii pași urmează drumuri fixate
în cod; în alții modelul alege singur următoarea unealtă și repetă până termină sarcina
[[11]](https://www.anthropic.com/research/building-effective-agents). Culorile înseamnă același lucru în toate
diagramele: albastru pentru date, galben pentru părți ale unui prompt, portocaliu pentru un pas sau un apel la model,
verde pentru un rezultat, roz pentru o greșeală. Aici fiecare cutie galbenă e un prompt: un pas cu o intrare și o
ieșire.

```mermaid
flowchart LR
  req("Cerere"):::data --> router("Router"):::prompt --> agentloop
  subgraph agentloop["Bucla agentului"]
    direction TB
    decide("Modelul decide"):::prompt -->|apel de unealtă| tools("Unelte, API-uri"):::step
    tools -->|rezultat| decide
  end
  memory[("Memorie, stare")]:::data -.- agentloop
  agentloop --> check("Verificarea răspunsului"):::prompt --> answer("Răspuns"):::good
  class agentloop box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Notebook-ul acesta construiește unul dintre aceste prompturi: routerul. Citește fiecare mesaj al clientului o dată,
la început, și decide unde merge. Rutarea se potrivește sarcinilor cu categorii distincte, mai bine tratate separat,
când clasificarea însăși se poate face precis [[11]](https://www.anthropic.com/research/building-effective-agents).
În sistemul unei bănci:

```mermaid
flowchart LR
  msg("Mesajul clientului"):::data --> intent("Programul de intenții<br/>banking77-intent.json"):::prompt
  intent -->|una din 77 de etichete| handlers{"Eticheta la handler<br/>un tabel în cod"}:::step
  handlers -->|"card_arrival, ..."| cards("Agentul pentru carduri"):::step
  handlers -->|"exchange_rate, ..."| payments("Agentul pentru plăți"):::step
  handlers -->|"pin_blocked, ..."| security("Fluxul de securitate"):::step
  handlers -->|fără handler încă| person("Un om"):::box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

La ce e bun acest pas:

- **Decide ce vede restul sistemului.** Fiecare handler are promptul și uneltele lui, făcute pentru un singur fel de
  cerere. Un mesaj trimis la handlerul greșit pornește cu promptul greșit și cu uneltele greșite.
- **Se măsoară și se schimbă separat.** Are setul lui de test și metrica lui, așa că un model nou, intenții noi sau un
  prompt nou sunt verificate aici înainte să ajungă în agent, iar restul agentului nu se schimbă.
- **E ieftin de rulat pe fiecare mesaj.** Îl face un model mic; modelele mai mari pot rămâne pentru handlere.
- **Aceeași metodă se potrivește și celorlalte cutii galbene.** Alegerea unei unelte, extragerea câmpurilor dintr-un
  mesaj sau verificarea unui răspuns sunt tot pași cu o intrare și o ieșire; fiecare poate fi îmbunătățit la fel,
  odată ce are exemple etichetate și o metrică.

Restul notebook-ului e despre acest singur pas: problema scrierii promptului lui de mână, ce schimbă DSPy și cei trei
pași de la sarcină până la routerul din agent.

## Problema

Routerul e un apel la un model de limbaj: citește un mesaj și îi alege intenția. Fără un framework, acel apel
înseamnă un șablon de prompt scris de mână, plus cod care transformă răspunsul modelului în ceva ce aplicația poate
folosi:

```python
# varianta obișnuită (o ilustrare, nu rulează aici)
PROMPT = """Classify the customer message into exactly one of these intents:
{intents}
Answer with the intent name only.

Message: {message}"""

reply = llm(PROMPT.format(intents=", ".join(INTENTS), message=message))
intent = reply.strip().lower()        # sperăm că răspunsul e doar numele intenției
if intent not in INTENTS:             # nu e: reîncercăm, ghicim sau renunțăm
    intent = "unknown"
```

```mermaid
flowchart LR
  A("Codul aplicației"):::step --> T("Șablon de prompt<br/>scris de mână"):::prompt --> L("Model"):::step --> X("Textul<br/>răspunsului"):::data --> P("Parsare<br/>scrisă de mână"):::step --> R("intenția"):::good
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Un pipeline sau un agent e același lucru de mai multe ori: fiecare pas are propriul șablon și propria parsare, legate
între ele în cod. Șablonul e singurul loc unde e descrisă sarcina, așa că sarcina, formularea, formatul răspunsului
și exemplele stau toate într-un singur text. Acel text e apoi ajustat într-o buclă:

```mermaid
flowchart LR
  W("Prompt scris de mână"):::prompt --> T("Probă pe câteva mesaje"):::data --> J("Judecat din ochi"):::bad
  J -->|un cuvânt schimbat| W
  N("Model nou"):::step -.->|totul de la capăt| W
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Pentru un demo e de ajuns. Într-o aplicație are patru puncte slabe:

- **Nimic nu e măsurat.** „Mai bun” înseamnă că a arătat mai bine pe cele câteva mesaje încercate; o reparație
  pentru un caz poate strica altele fără să observe nimeni.
- **E legat de un singur model.** Nimic nu garantează că o formulare ajustată pentru un model merge la fel de bine cu
  următorul, așa că o schimbare de model înseamnă o nouă ajustare.
- **E lipit de cod.** Sarcina, formatul și parsarea sunt amestecate în texte și în codul din jurul lor, iar fiecare pas
  dintr-un pipeline are propriile lui de întreținut.
- **Datele nu sunt folosite.** De obicei există exemple etichetate (mesaje vechi și echipa care s-a ocupat de ele),
  dar bucla merge pe gust.

Articolul DSPy [[1]](https://arxiv.org/abs/2310.03714) pornește de la aceeași observație: pipeline-urile cu modele
de limbaj sunt construite mai ales din șabloane de prompt scrise direct în cod și găsite prin încercări.

## Ce este DSPy

DSPy [[1]](https://arxiv.org/abs/2310.03714) este un framework Python open-source de la Stanford NLP
(cod: [github.com/stanfordnlp/dspy](https://github.com/stanfordnlp/dspy), documentație: [dspy.ai](https://dspy.ai/)),
cu care scrii programe care apelează modele de limbaj, în loc să le scrii prompturile. Păstrează drumul de mai sus,
dar schimbă cine scrie ce.

### Ce se schimbă

Programatorul declară pasul: intrările, ieșirile și un rând care spune ce face. Această declarație e
*[semnătura](https://dspy.ai/current/diving-deeper/signatures-in-depth/)* (signature). DSPy scrie promptul pornind de la ea și citește
răspunsul înapoi în câmpuri cu tip, așa că nu mai există nici șablon, nici cod de parsare. DSPy mai adaugă ceva nou,
înainte ca aplicația să ruleze: un *[optimizator](https://dspy.ai/current/api/optimizers/)* care folosește exemple etichetate și o
metrică pentru a scrie instrucțiunea și a alege exemplele care intră în prompt.

```mermaid
flowchart TD
  subgraph runtime["La fiecare apel"]
    direction LR
    A("Codul aplicației"):::step --> M("Modul<br/>+ semnătură"):::step --> AD("Adaptor"):::step
    AD <-->|prompt, răspuns| L("Model"):::step
    AD --> R("pred.label"):::good
  end
  subgraph compile["O dată, înainte: nou în DSPy"]
    direction LR
    D("Exemple etichetate"):::data --> O("Optimizator"):::step
    Me("Metrică"):::data --> O
    O --> J("Instrucțiune<br/>+ exemple"):::prompt
  end
  compile -->|încărcate în modul| runtime
  class runtime,compile box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

| | Prompt scris de mână | Cu DSPy |
|---|---|---|
| Sarcina e descrisă în | un text de prompt | o semnătură: câmpuri cu tip și un docstring |
| Promptul e scris de | programator | adaptor, pornind de la semnătură |
| Răspunsul e parsat de | cod scris special | adaptor, în câmpuri cu tip |
| Instrucțiunea și exemplele | scrise și ajustate de mână | scrise de mână sau găsite de un optimizator din date |
| Un model nou | promptul se ajustează din nou | se schimbă un rând; optimizatorul poate rula din nou |
| Un pipeline sau un agent | șabloane legate în cod | module apelate din Python obișnuit |

### Un apel, pas cu pas

```mermaid
sequenceDiagram
  participant App as Codul aplicației
  participant P as Predict(Intent)
  participant A as Adaptor
  participant LM as Model
  App->>P: classify(text="My PIN is blocked, what do I do?")
  P->>A: semnătura, instrucțiunea, exemplele, intrarea
  A->>LM: prompt cu câmpurile, instrucțiunea și exemplele
  LM-->>A: textul răspunsului
  A-->>P: label = "pin_blocked", verificat printre cele 77 de nume
  P-->>App: Prediction(label="pin_blocked")
```

Promptul în sine, exact cum îl scrie DSPy, apare la pasul 1, după primul apel real.

### Ce schimbă un optimizator și ce nu

```mermaid
flowchart TD
  subgraph tuned["Schimbate de optimizator"]
    direction LR
    I("Instrucțiunea"):::prompt ~~~ E("Exemplele"):::prompt
  end
  subgraph fixed["Neschimbate: codul, semnătura, modelul"]
    direction LR
    M("Mesaj"):::data --> P("dspy.Predict(Intent)"):::step --> L("Model"):::step --> O("label"):::good
  end
  tuned -->|puse în prompt| fixed
  class tuned,fixed box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Un optimizator schimbă doar textul care intră în prompt: instrucțiunea și exemplele. Codul aplicației, semnătura și
modelul rămân cum sunt. Modelul nu e antrenat: ponderile lui, numerele învățate la antrenare, nu se schimbă. DSPy
numește această căutare *compilarea* programului; rezultatul e același program, cu altă instrucțiune și alte exemple
înăuntru, salvat într-un fișier ca un model antrenat.

### Ce iese și unde e nevoie de DSPy

DSPy e necesar ca să scrie promptul și să-l caute. Aplicația nu trebuie neapărat să-l ruleze: o căutare produce o
instrucțiune și exemple, iar routerul le poate folosi în două feluri (pasul 3 le face pe amândouă):

```mermaid
flowchart LR
  saved("banking77-intent.json"):::data --> withdspy("Încărcat cu DSPy<br/>în aplicație"):::step --> model("Modelul"):::good
  saved --> export("Promptul exportat<br/>o dată"):::prompt --> plain("Trimis cu<br/>orice client"):::step --> model
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

| | Cu DSPy | Ca prompt simplu |
|---|---|---|
| Aplicația rulează | DSPy și programul salvat (3.3), în aplicație sau în spatele unui API ([Deployment](https://dspy.ai/current/tutorials/deployment/)) | propriul client pentru API-ul modelului (3.4) |
| Încarcă | `banking77-intent.json` | `banking77-intent.prompt.json`: modelul, nivelul de effort, textul de sistem și replicile cu exemple |
| Eticheta e citită de | DSPy | câteva rânduri de cod |
| După o căutare nouă | se încarcă noul fișier JSON | promptul se exportă din nou |

### Piesele

| Piesa | Ce face | În acest notebook |
|---|---|---|
| [Semnătură](https://dspy.ai/current/diving-deeper/signatures-in-depth/) (signature) | declară intrările, ieșirile și sarcina într-un rând | `Intent`: `text` → `label` |
| [Modul](https://dspy.ai/current/diving-deeper/modules/) | apelează modelul pentru o semnătură: [`Predict`](https://dspy.ai/current/api/modules/Predict/) răspunde direct, [`ChainOfThought`](https://dspy.ai/current/api/modules/ChainOfThought/) raționează întâi, [`ReAct`](https://dspy.ai/current/api/modules/ReAct/) folosește unelte | `dspy.Predict(Intent)` |
| [Adaptor](https://dspy.ai/current/diving-deeper/adapters/) | scrie mesajele trimise modelului și citește răspunsul înapoi în câmpuri | cel implicit, `XMLAdapter` |
| [Model](https://dspy.ai/current/getting-started/installation/) | orice model printr-un API, sau unul local | [Claude Haiku 5.5](https://platform.claude.com/docs/en/about-claude/models/overview) |
| [Metrică](https://dspy.ai/current/diving-deeper/metrics-and-evaluation/) | o funcție Python care notează un răspuns | potrivirea exactă |
| [Optimizator](https://dspy.ai/current/api/optimizers/) | caută instrucțiunea și exemplele, după metrică | trei, la pasul 2 |

Aceleași piese construiesc clasificatoare ca acesta, extragerea de câmpuri din documente, răspunsuri la întrebări pe
baza unor documente ([RAG](https://arxiv.org/abs/2005.11401)) și agenți care folosesc unelte
([ReAct](https://arxiv.org/abs/2210.03629)). Un pipeline e cod Python obișnuit care apelează mai multe module, iar un
optimizator le poate ajusta pe toate împreună [[2]](https://doi.org/10.18653/v1/2024.emnlp-main.525).

## Trei pași de la o sarcină la o aplicație

Folosirea DSPy într-o aplicație înseamnă trei pași. Restul notebook-ului îi urmează pe o singură sarcină: împărțirea
mesajelor clienților unei bănci în 77 de intenții.

```mermaid
flowchart TD
  subgraph prep["1 · Pregătire"]
    direction LR
    a1("Definirea pasului"):::step --> a2("Etichetarea exemplelor"):::data --> a3("Împărțirea datelor"):::data --> a4("Metrica și<br/>regula de decizie"):::step
  end
  subgraph search["2 · Căutare"]
    direction LR
    b1("Linia de bază"):::step --> b2("Optimizatoare"):::step --> b3("Alegerea<br/>după regulă"):::good
  end
  subgraph ship["3 · Livrare"]
    direction LR
    c1("Verificare pe test"):::good --> c2("Calculul costului"):::step --> c3("În agent"):::step --> c4("Evaluare pe loc"):::good
  end
  prep --> search --> ship
  class prep,search,ship box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

| Pasul | Ce se face | Ce rezultă | În acest notebook |
|---|---|---|---|
| 1 · Pregătire | se definește pasul, se adună și se etichetează exemple, se împart, se scriu metrica și regula care va alege | un program care rulează, patru seturi de exemple, o metrică, o regulă de decizie | semnătura `Intent`, Banking77 (200 / 300 / 1.000 / 2.580 de mesaje), potrivirea exactă, un test pe perechi |
| 2 · Căutare | se notează programul așa cum e, rulează optimizatoarele pe antrenare și validare, se alege după regulă pe setul de selecție | o instrucțiune și exemple mai bune, sau dovada că promptul vechi rămâne | BootstrapRS, MIPROv2 (cu și fără exemple), GEPA |
| 3 · Livrare | programul ales e notat o dată pe test, se calculează costul, se salvează, se pune în agent (cu DSPy sau ca prompt simplu) și se evaluează din nou acolo | un fișier JSON, promptul pe care îl trimite, codul care le folosește, criteriile de urmărit | 2.580 de mesaje de test, costurile, `banking77-intent.json`, `banking77-intent.prompt.json` |

Cea mai mare parte a muncii e la pasul 1: o căutare poate fi doar atât de bună cât exemplele și metrica pe care le
primește.

## Configurare

Notebook-ul apelează [Claude Haiku 5.5](https://platform.claude.com/docs/en/about-claude/models/overview), cel mai
ieftin model actual de la Anthropic ([prețuri](https://platform.claude.com/docs/en/about-claude/pricing)), prin DSPy.
Modelul face parte din pregătire: promptul e ajustat pentru modelul cu care rulează căutarea, deci căutarea ar trebui
să ruleze cu modelul pe care îl va folosi aplicația. La fel și nivelul lui de [effort](https://platform.claude.com/docs/en/build-with-claude/effort), cât poate
raționa modelul înainte să răspundă: `medium` implicit la Claude Haiku 5.5. Notebook-ul setează `low`, pe care
documentația îl descrie ca nivelul cel mai eficient, pentru sarcini mai simple; alegerea uneia din 77 de etichete e
una dintre ele. Cheia vine dintr-un fișier `.env` local (`ANTHROPIC_API_KEY=...`)
sau, în [Colab](https://colab.research.google.com/), din panoul Secrets (iconița cu cheie din stânga), sub același
nume.

```python
import sys

if "google.colab" in sys.modules:   # in Colab: the versions this notebook was run with
    %pip install -q dspy==3.5.0 datasets==5.2.0 optuna==5.1.0 anthropic==2.20.0
# elsewhere: pip install dspy==3.5.0 datasets==5.2.0 optuna==5.1.0 anthropic==2.20.0 matplotlib pandas python-dotenv
```

```python
import os

if "google.colab" in sys.modules:
    from google.colab import userdata
    os.environ["ANTHROPIC_API_KEY"] = userdata.get("ANTHROPIC_API_KEY")
else:
    from dotenv import load_dotenv
    load_dotenv()                    # the key (and where caches go) from a local .env file
assert os.environ.get("ANTHROPIC_API_KEY"), "Set ANTHROPIC_API_KEY first."

import dspy

EFFORT = "low"                   # how much the model may reason before it answers

lm = dspy.LM("anthropic/claude-haiku-5-5", num_retries=8, reasoning_effort=EFFORT)
dspy.configure(lm=lm)
print("DSPy", dspy.__version__, "·", lm.model, "· effort", EFFORT)
```

<div class="nb-output" markdown="1">

```text
DSPy 3.5.0 · anthropic/claude-haiku-5-5 · effort low
```

</div>

Fiecare apel făcut de DSPy e înregistrat în `history`-ul modelului, cu tokenii și costul lui. O funcție mică îi
adună pentru un pas al notebook-ului, pe toate modelele folosite (GEPA mai adaugă unul, mai târziu). DSPy are și un
cache: o cerere trimisă deja primește răspunsul de pe disc, gratuit. Astfel de răspunsuri sunt înregistrate fără
tokeni, așa că funcția le numără separat și le lasă în afara costului.

```python
from datetime import datetime

MODELS = [lm]

def now():
    return datetime.now().isoformat()

def spent(since):
    """Calls, tokens and dollars spent by the models since the time `since`."""
    calls = [h for m in MODELS for h in m.history if h["timestamp"] >= since]
    paid = [h for h in calls if h.get("usage")]   # an answer from DSPy's cache has no usage and costs nothing
    return {
        "calls": len(paid),
        "from cache": len(calls) - len(paid),
        "input tokens": sum(h["usage"].get("prompt_tokens", 0) for h in paid),
        "output tokens": sum(h["usage"].get("completion_tokens", 0) for h in paid),
        "cost ($)": sum(h.get("cost") or 0 for h in paid),
    }
```

## Pasul 1 · Pregătire

Înainte de orice căutare sunt necesare cinci lucruri: pasul, exemple etichetate, seturi separate, o metrică și
regula care va alege câștigătorul.

### 1.1 Definirea pasului

Se scrie ce intră și ce iese. Aici intră mesajul unui client și iese una dintre cele 77 de intenții folosite de bancă.
Dacă un pas nu poate fi scris așa, nu e pregătit pentru o căutare: sarcina nu e încă limpede sau sunt de fapt mai mulți
pași, care ar trebui separați.

Numele celor 77 de intenții vin cu setul de date folosit la 1.2:

```python
from datasets import load_dataset

data = load_dataset("PolyAI/banking77")
LABELS = data["train"].features["label"].names   # the 77 intent names, in the order of their numbers
print(len(LABELS), "intents:", ", ".join(LABELS[:4]), "...")
```

<div class="nb-output" markdown="1">

```text
77 intents: activate_my_card, age_limit, apple_pay_or_google_pay, atm_support ...
```

</div>

Semnătura spune același lucru în cod. Docstring-ul e instrucțiunea;
[`Literal`](https://docs.python.org/3/library/typing.html#typing.Literal) enumeră cele 77 de răspunsuri permise, deci
modelul trebuie să aleagă unul dintre ele. [`dspy.Predict`](https://dspy.ai/current/api/modules/Predict/) transformă semnătura într-un
apel la model. Nu există niciun text de prompt nicăieri. Un apel, pe mesajul din diagrama de mai sus:

```python
from typing import Literal

class Intent(dspy.Signature):
    """Classify a customer message to a bank into one intent."""
    text: str = dspy.InputField()
    label: Literal[tuple(LABELS)] = dspy.OutputField()

classify = dspy.Predict(Intent)

pred = classify(text="My PIN is blocked, what do I do?")
print(pred.label)
```

<div class="nb-output" markdown="1">

```text
pin_blocked
```

</div>

Acesta e promptul scris de DSPy din semnătură și răspunsul modelului, așa cum le afișează
[`dspy.inspect_history`](https://dspy.ai/current/api/utils/inspect_history/). Merită citit o dată: instrucțiunea e docstring-ul din
`Intent`, iar cele 77 de intenții sunt enumerate în câmpul de ieșire. Căutările de la pasul 2 schimbă instrucțiunea,
exemplele sau pe amândouă.

```python
dspy.inspect_history(n=1)
```

<div class="nb-output" markdown="1">

```text
[2026-12-12T19:32:21.650371]

System message:

Your input fields are:
1. `text` (str):
Your output fields are:
1. `label` (Literal['activate_my_card', 'age_limit', 'apple_pay_or_google_pay', 'atm_support', 'automatic_top_up', 'balance_not_updated_after_bank_transfer', 'balance_not_updated_after_cheque_or_cash_deposit', 'beneficiary_not_allowed', 'cancel_transfer', 'card_about_to_expire', 'card_acceptance', 'card_arrival', 'card_delivery_estimate', 'card_linking', 'card_not_working', 'card_payment_fee_charged', 'card_payment_not_recognised', 'card_payment_wrong_exchange_rate', 'card_swallowed', 'cash_withdrawal_charge', 'cash_withdrawal_not_recognised', 'change_pin', 'compromised_card', 'contactless_not_working', 'country_support', 'declined_card_payment', 'declined_cash_withdrawal', 'declined_transfer', 'direct_debit_payment_not_recognised', 'disposable_card_limits', 'edit_personal_details', 'exchange_charge', 'exchange_rate', 'exchange_via_app', 'extra_charge_on_statement', 'failed_transfer', 'fiat_currency_support', 'get_disposable_virtual_card', 'get_physical_card', 'getting_spare_card', 'getting_virtual_card', 'lost_or_stolen_card', 'lost_or_stolen_phone', 'order_physical_card', 'passcode_forgotten', 'pending_card_payment', 'pending_cash_withdrawal', 'pending_top_up', 'pending_transfer', 'pin_blocked', 'receiving_money', 'Refund_not_showing_up', 'request_refund', 'reverted_card_payment?', 'supported_cards_and_currencies', 'terminate_account', 'top_up_by_bank_transfer_charge', 'top_up_by_card_charge', 'top_up_by_cash_or_cheque', 'top_up_failed', 'top_up_limits', 'top_up_reverted', 'topping_up_by_card', 'transaction_charged_twice', 'transfer_fee_charged', 'transfer_into_account', 'transfer_not_received_by_recipient', 'transfer_timing', 'unable_to_verify_identity', 'verify_my_identity', 'verify_source_of_funds', 'verify_top_up', 'virtual_card_not_working', 'visa_or_mastercard', 'why_verify_identity', 'wrong_amount_of_cash_received', 'wrong_exchange_rate_for_cash_withdrawal']):
Output format (replace placeholders):
<label>
{label}        # note: the value you produce must exactly match (no extra characters) one of: activate_my_card; age_limit; apple_pay_or_google_pay; atm_support; automatic_top_up; balance_not_updated_after_bank_transfer; balance_not_updated_after_cheque_or_cash_deposit; beneficiary_not_allowed; cancel_transfer; card_about_to_expire; card_acceptance; card_arrival; card_delivery_estimate; card_linking; card_not_working; card_payment_fee_charged; card_payment_not_recognised; card_payment_wrong_exchange_rate; card_swallowed; cash_withdrawal_charge; cash_withdrawal_not_recognised; change_pin; compromised_card; contactless_not_working; country_support; declined_card_payment; declined_cash_withdrawal; declined_transfer; direct_debit_payment_not_recognised; disposable_card_limits; edit_personal_details; exchange_charge; exchange_rate; exchange_via_app; extra_charge_on_statement; failed_transfer; fiat_currency_support; get_disposable_virtual_card; get_physical_card; getting_spare_card; getting_virtual_card; lost_or_stolen_card; lost_or_stolen_phone; order_physical_card; passcode_forgotten; pending_card_payment; pending_cash_withdrawal; pending_top_up; pending_transfer; pin_blocked; receiving_money; Refund_not_showing_up; request_refund; reverted_card_payment?; supported_cards_and_currencies; terminate_account; top_up_by_bank_transfer_charge; top_up_by_card_charge; top_up_by_cash_or_cheque; top_up_failed; top_up_limits; top_up_reverted; topping_up_by_card; transaction_charged_twice; transfer_fee_charged; transfer_into_account; transfer_not_received_by_recipient; transfer_timing; unable_to_verify_identity; verify_my_identity; verify_source_of_funds; verify_top_up; virtual_card_not_working; visa_or_mastercard; why_verify_identity; wrong_amount_of_cash_received; wrong_exchange_rate_for_cash_withdrawal
</label>
In adhering to this structure, your objective is: 
        Classify a customer message to a bank into one intent.


User message:

<text>
My PIN is blocked, what do I do?
</text>

Output format (replace placeholders):
<label>
{label}        # note: the value you produce must exactly match (no extra characters) one of: activate_my_card; age_limit; apple_pay_or_google_pay; atm_support; automatic_top_up; balance_not_updated_after_bank_transfer; balance_not_updated_after_cheque_or_cash_deposit; beneficiary_not_allowed; cancel_transfer; card_about_to_expire; card_acceptance; card_arrival; card_delivery_estimate; card_linking; card_not_working; card_payment_fee_charged; card_payment_not_recognised; card_payment_wrong_exchange_rate; card_swallowed; cash_withdrawal_charge; cash_withdrawal_not_recognised; change_pin; compromised_card; contactless_not_working; country_support; declined_card_payment; declined_cash_withdrawal; declined_transfer; direct_debit_payment_not_recognised; disposable_card_limits; edit_personal_details; exchange_charge; exchange_rate; exchange_via_app; extra_charge_on_statement; failed_transfer; fiat_currency_support; get_disposable_virtual_card; get_physical_card; getting_spare_card; getting_virtual_card; lost_or_stolen_card; lost_or_stolen_phone; order_physical_card; passcode_forgotten; pending_card_payment; pending_cash_withdrawal; pending_top_up; pending_transfer; pin_blocked; receiving_money; Refund_not_showing_up; request_refund; reverted_card_payment?; supported_cards_and_currencies; terminate_account; top_up_by_bank_transfer_charge; top_up_by_card_charge; top_up_by_cash_or_cheque; top_up_failed; top_up_limits; top_up_reverted; topping_up_by_card; transaction_charged_twice; transfer_fee_charged; transfer_into_account; transfer_not_received_by_recipient; transfer_timing; unable_to_verify_identity; verify_my_identity; verify_source_of_funds; verify_top_up; virtual_card_not_working; visa_or_mastercard; why_verify_identity; wrong_amount_of_cash_received; wrong_exchange_rate_for_cash_withdrawal
</label>

Use this format for text outputs. Put field tags on separate lines. Write string values literally, without XML or JSON escaping.


Response:

<label>
pin_blocked
</label>
```

</div>

### 1.2 Exemple etichetate

O căutare învață din exemple: intrări împreună cu răspunsul pe care l-ar accepta un om. Ele trebuie să semene cu
traficul real, luate din loguri sau tichete și etichetate de oameni. Ghidul DSPy spune că 30 de exemple ajută deja și
recomandă cel puțin 300
[[6]](https://github.com/stanfordnlp/dspy/blob/0ccdb1415caefc9a0d10adf98cd4a2d74387ce4a/docs/docs/learn/optimization/overview.md);
contează mai mult să acopere cazurile grele decât numărul lor.

Aici exemplele există deja. Banking77 [[3]](https://doi.org/10.18653/v1/2020.nlp4convai-1.5) e un set de date public
cu mesaje de la clienții unei bănci ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)), fiecare etichetat cu
intenția din spatele lui. E un test bun pentru prompturi: multe dintre cele 77 de intenții sunt apropiate între ele,
iar un răspuns greșit e ușor de numărat. A fost încărcat mai sus, din
[Hugging Face Hub](https://huggingface.co/datasets/PolyAI/banking77), cu biblioteca
[`datasets`](https://huggingface.co/docs/datasets):

```python
print(data, "\n")
row = data["train"][0]
print("one row:", row)
print(f"label {row['label']} is {LABELS[row['label']]!r}")
```

<div class="nb-output" markdown="1">

```text
DatasetDict({
    train: Dataset({
        features: ['text', 'label'],
        num_rows: 10003
    })
    test: Dataset({
        features: ['text', 'label'],
        num_rows: 3080
    })
}) 

one row: {'text': 'I am still waiting on my card?', 'label': 11}
label 11 is 'card_arrival'
```

</div>

Două părți oficiale, *train* (antrenare) și *test*. Fiecare rând are doar două câmpuri: `text`, mesajul așa cum
l-a scris clientul, și `label`, numărul intenției lui; `LABELS` transformă numărul în nume.

Partea grea e că multe intenții sunt apropiate. Câte două mesaje de antrenare din cinci intenții despre carduri și
cursuri de schimb:

```python
import pandas as pd

by_intent = {}
for r in data["train"]:
    by_intent.setdefault(LABELS[r["label"]], []).append(r["text"])

CLOSE = ["card_arrival", "card_delivery_estimate", "card_payment_not_recognised",
         "card_payment_wrong_exchange_rate", "exchange_rate"]
pd.DataFrame([{"intent": name, "message": text} for name in CLOSE for text in by_intent[name][:2]])
```

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>intent</th>
      <th>message</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>0</th>
      <td>card_arrival</td>
      <td>I am still waiting on my card?</td>
    </tr>
    <tr>
      <th>1</th>
      <td>card_arrival</td>
      <td>What can I do if my card still hasn't arrived ...</td>
    </tr>
    <tr>
      <th>2</th>
      <td>card_delivery_estimate</td>
      <td>Can it specifically be delivered on a certain ...</td>
    </tr>
    <tr>
      <th>3</th>
      <td>card_delivery_estimate</td>
      <td>I need to get my card quickly</td>
    </tr>
    <tr>
      <th>4</th>
      <td>card_payment_not_recognised</td>
      <td>There's a payment with my card that I didn't p...</td>
    </tr>
    <tr>
      <th>5</th>
      <td>card_payment_not_recognised</td>
      <td>My statement indicates I made a payment to an ...</td>
    </tr>
    <tr>
      <th>6</th>
      <td>card_payment_wrong_exchange_rate</td>
      <td>Last Saturday, I was charged extra for the exc...</td>
    </tr>
    <tr>
      <th>7</th>
      <td>card_payment_wrong_exchange_rate</td>
      <td>Hi, I am disappointed to see such a bad exchan...</td>
    </tr>
    <tr>
      <th>8</th>
      <td>exchange_rate</td>
      <td>What is my money worth in other countries?</td>
    </tr>
    <tr>
      <th>9</th>
      <td>exchange_rate</td>
      <td>Will my money be of equal value when I travel ...</td>
    </tr>
  </tbody>
</table>
</div>

</div>

Câte mesaje de antrenare are fiecare intenție și cât de lungi sunt mesajele:

```python
import matplotlib.pyplot as plt
%config InlineBackend.figure_format = "svg"

BLUE, ORANGE, INK, MUTED, GRID = "#257de0", "#f47230", "#191919", "#666666", "#e6e6e6"
plt.rcParams.update({
    "figure.facecolor": "white", "axes.facecolor": "white", "savefig.facecolor": "white",
    "axes.edgecolor": MUTED, "axes.labelcolor": INK, "text.color": INK, "xtick.color": MUTED, "ytick.color": MUTED,
    "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True, "grid.color": GRID,
    "axes.axisbelow": True, "font.size": 10, "legend.frameon": False,
})

counts = pd.Series({name: len(texts) for name, texts in by_intent.items()}).sort_values(ascending=False)
words = pd.Series([len(r["text"].split()) for r in data["train"]])

fig, ax = plt.subplots(figsize=(7, 2.4))
ax.bar(range(len(counts)), counts.values, color=BLUE, width=0.8)
ax.set_xticks([])
ax.set_xlabel("the 77 intents, from most to fewest messages")
ax.set_ylabel("training messages")
ax.grid(axis="x", visible=False)
plt.show()
print(f"messages per intent: {counts.min()} to {counts.max()} · words per message: median {words.median():.0f}, "
      f"longest {words.max()}")
```

<div class="nb-output" markdown="1">

![Rezultatul celulei 22](/images/posts/dspy-prompt-search/cell-22-1.svg)

</div>

<div class="nb-output" markdown="1">

```text
messages per intent: 35 to 187 · words per message: median 10, longest 79
```

</div>

**Un set propriu.** Fără un set de date public, exemplele sunt un fișier pe care îl scrie echipa: un rând pentru
fiecare exemplu, cu intrarea și răspunsul. Câteva reguli îl fac bun pentru o căutare:

- Intrările se iau din traficul real (loguri, tichete, e-mailuri), nu se inventează, iar datele personale se șterg
  înainte.
- Se scrie un ghid scurt de etichetare: un rând pentru fiecare intenție, care spune ce intră acolo, cu un caz-limită
  sau două. Doi oameni care etichetează același mesaj ar trebui să aleagă aceeași intenție; dacă des nu o fac,
  intențiile (sau pasul) trebuie lucrate înainte de orice căutare.
- Se păstrează cazurile grele: intenții apropiate, mesaje scurte sau vagi, greșelile pe care le face sistemul actual.

Așa arată un astfel de fișier, în formatul [JSON Lines](https://jsonlines.org/), scris aici din câte un mesaj de
antrenare pentru trei intenții, și așa devine exemple DSPy:

```python
import json

with open("my_examples.jsonl", "w") as f:   # a team's own file: one example per line
    for name in ["card_arrival", "exchange_rate", "pin_blocked"]:
        f.write(json.dumps({"text": by_intent[name][0], "label": name}) + "\n")
print(open("my_examples.jsonl").read())

mine = [dspy.Example(**json.loads(line)).with_inputs("text") for line in open("my_examples.jsonl")]
print(mine[0])
```

<div class="nb-output" markdown="1">

```text
{"text": "I am still waiting on my card?", "label": "card_arrival"}
{"text": "What is my money worth in other countries?", "label": "exchange_rate"}
{"text": "I have exceeded the number of PIN attempts", "label": "pin_blocked"}

Example({'text': 'I am still waiting on my card?', 'label': 'card_arrival'}) (input_keys={'text'})
```

</div>

Fiecare rând devine un [`dspy.Example`](https://dspy.ai/current/deep-dive/data-handling/examples/); `with_inputs("text")` marchează
mesajul ca intrare, ca DSPy să știe că `label` e răspunsul de prezis. Un tabel sau un fișier CSV merge la fel: două
coloane, `text` și `label`.

### 1.3 Împărțirea datelor

Exemplele sunt folosite în patru feluri, iar ținerea lor separată face cifra finală onestă:

```mermaid
flowchart LR
  subgraph loop["Folosite iar și iar în timpul unei căutări"]
    direction LR
    TR("Antrenare · 200<br/>exemple, feedback"):::data --> C("Prompturi<br/>candidate"):::prompt --> V("Validare · 300<br/>rulare și notare"):::step
    V -->|următorul candidat| C
  end
  loop -->|cel mai bun din fiecare căutare| S("Selecție · 1.000<br/>alegere după regulă"):::step -->|alegerea| T("Test · 2.580<br/>notat o dată"):::good
  class loop box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Setul de *antrenare* dă exemplele și feedbackul, setul de *validare* notează candidații în interiorul fiecărei
căutări, setul de *selecție* alege între căutări și programul de pornire, iar setul de *test* dă cifra finală și nu
alege niciodată nimic. Dacă un program e schimbat din cauza greșelilor lui pe test, setul de test a devenit și el
date de căutare.

**De ce selecția e un set separat.** Fiecare căutare întoarce candidatul cu cel mai bun dintre multe scoruri pe
validare, iar cel mai bun dintre multe scoruri cu zgomot e probabil mare în parte din noroc. Comparate pe mesajele pe
care au fost ajustate, căutările îl favorizează pe cel mai norocos; setul de selecție nu e folosit de nicio căutare.
E și mai mare, pentru că zgomotul unei acurateți scade cu numărul de mesaje: în jur de 75%, eroarea ei standard e de
aproximativ 2,5 puncte pe 300 de mesaje și 1,4 puncte pe 1.000. Validarea rămâne la 300 pentru că așa își fixează
căutările bugetul: cu `auto="medium"`, MIPROv2 notează cel mult 300 de mesaje de validare, oricâte ar primi
([setările lui](https://github.com/stanfordnlp/dspy/blob/4e9db7a83e71e4c36315a2402ae7ffd0c6493404/dspy/teleprompt/mipro_optimizer_v2.py#L46-L50)),
iar bugetul lui GEPA crește cu mărimea setului.

Antrenarea, validarea și selecția sunt extrase din partea oficială de antrenare, testul din partea oficială de test.
O versiune anterioară a acestui notebook a ales pe cele 300 de mesaje de validare și a notat pe 500 de mesaje de
test; configurația de aici a fost schimbată din cauza a ce au arătat acele 500. Ele au influențat o decizie, deci
sunt lăsate deoparte, iar setul de test e format din celelalte 2.580:

```python
import random

def to_examples(rows):
    return [dspy.Example(text=r["text"], label=LABELS[r["label"]]).with_inputs("text") for r in rows]

pool = to_examples(data["train"])
random.Random(0).shuffle(pool)
trainset, valset, selectset = pool[:200], pool[200:500], pool[500:1500]

official_test = to_examples(data["test"])
earlier = set(random.Random(1).sample(range(len(official_test)), 500))   # the earlier version's test messages
testset = [ex for i, ex in enumerate(official_test) if i not in earlier]

print(f"train {len(trainset)} · validation {len(valset)} · selection {len(selectset)} · test {len(testset)}\n")
print(testset[0])
```

<div class="nb-output" markdown="1">

```text
train 200 · validation 300 · selection 1000 · test 2580

Example({'text': 'How do I locate my card?', 'label': 'card_arrival'}) (input_keys={'text'})
```

</div>

### 1.4 Metrica

Metrica decide ce optimizează fiecare căutare de la pasul 2. Aici e potrivirea exactă: un răspuns primește 1 când
intenția prezisă e cea din etichetă și 0 altfel.

```mermaid
flowchart LR
  Q("“I still have not received<br/>my new card”"):::data --> A1("card_arrival"):::good --> Y("1 · acceptat"):::good
  Q --> A2("card_delivery_estimate"):::bad --> N("0 · respins"):::bad
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Pentru text liber, metrica e mai greu de scris: o regulă, o comparație cu un răspuns de referință sau un al doilea
model în rol de evaluator [[9]](https://arxiv.org/abs/2306.05685), care costă apeluri și trebuie verificat la rândul
lui. Oricare ar fi, căutarea optimizează exact ce măsoară ea, cu tot cu scăpările ei. Căutarea 3 are nevoie de o
metrică ce spune și, într-o propoziție, ce a mers prost; e scrisă acolo.

```python
def exact_match(example, pred, trace=None):
    return example.label == pred.label

first = dspy.Example(text="My PIN is blocked, what do I do?", label="pin_blocked").with_inputs("text")
print(first.text, "->", exact_match(first, pred))   # the call from 1.1, with its label in the dataset
```

<div class="nb-output" markdown="1">

```text
My PIN is blocked, what do I do? -> True
```

</div>

### 1.5 Regula după care se alege câștigătorul

Regula care alege programul pentru aplicație se scrie acum, înainte de orice căutare, ca niciun rezultat să nu o
poată îndoi. O căutare merită livrată doar dacă bate clar programul de pornire, nu prin câteva mesaje norocoase:

- Fiecare program e comparat cu linia de bază pe aceleași 1.000 de mesaje de selecție: câte repară și câte strică.
- [Testul McNemar](https://en.wikipedia.org/wiki/McNemar%27s_test) [[12]](https://doi.org/10.1007/BF02295996) dă
  șansa unei împărțiri între mesaje reparate și stricate cel puțin la fel de inegale dacă cele două programe ar fi la
  fel de bune. E testul recomandat pentru a compara două metode de învățare care pot fi rulate o singură dată
  [[13]](https://doi.org/10.1162/089976698300017197), cum e aici o căutare plătită.
- Un program se califică dacă repară mai mult decât strică și acea șansă e sub 5% împărțit la numărul de programe
  comparate cu linia de bază ([corecția Bonferroni](https://en.wikipedia.org/wiki/Bonferroni_correction)): cu cât
  sunt comparate mai multe programe, cu atât e mai probabil ca unul să câștige din noroc.
- Dintre programele care se califică, e ales cel cu cea mai bună acuratețe pe selecție. Dacă niciunul nu se
  califică, rămâne linia de bază.

Acuratețile pe test vin cu un interval de 95%,
[intervalul Wilson](https://en.wikipedia.org/wiki/Binomial_proportion_confidence_interval#Wilson_score_interval)
[[14]](https://doi.org/10.1080/01621459.1927.10502953): plaja în care e probabil să fie acuratețea pe toate mesajele
de acest fel. În cod, cu câteva împărțiri inventate pe 1.000 de mesaje, ca să se vadă unde cade pragul:

```python
from math import comb, sqrt

def label(pred):
    return getattr(pred, "label", None)

def changes(base, other):
    """Messages `other` fixed and broke compared with `base`: two runs of dspy.Evaluate on the same set."""
    pairs = list(zip(base.results, other.results))
    assert all(a[0].text == b[0].text for a, b in pairs)
    fixed = [(ex, label(p0), label(p1)) for (ex, p0, s0), (_, p1, s1) in pairs if not s0 and s1]
    broken = [(ex, label(p0), label(p1)) for (ex, p0, s0), (_, p1, s1) in pairs if s0 and not s1]
    return fixed, broken

def mcnemar_p(fixed, broken):
    """Exact McNemar test: the chance of a split at least this uneven if both programs were equally good."""
    n, k = fixed + broken, min(fixed, broken)
    return min(1.0, 2 * sum(comb(n, i) for i in range(k + 1)) / 2 ** n) if n else 1.0

def qualifies(fixed, broken, compared):
    """The rule: more fixed than broken, and p below 5% divided by the number of programs compared."""
    return fixed > broken and mcnemar_p(fixed, broken) < 0.05 / compared

def wilson(correct, n, z=1.96):
    """95% interval for an accuracy, in percent."""
    p = correct / n
    centre, half = p + z * z / (2 * n), z * sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return tuple(100 * (centre + sign * half) / (1 + z * z / n) for sign in (-1, 1))

for fixed, broken in [(60, 40), (70, 40), (80, 40)]:
    print(f"fixed {fixed}, broken {broken} (net {(fixed - broken) / 10:+.0f} points): "
          f"p = {mcnemar_p(fixed, broken):.4f}, qualifies against 4 programs: {qualifies(fixed, broken, 4)}")
low, high = wilson(760, 1000)
print(f"760 of 1,000 right: 76.0%, 95% interval {low:.1f} to {high:.1f}%")
```

<div class="nb-output" markdown="1">

```text
fixed 60, broken 40 (net +2 points): p = 0.0569, qualifies against 4 programs: False
fixed 70, broken 40 (net +3 points): p = 0.0054, qualifies against 4 programs: True
fixed 80, broken 40 (net +4 points): p = 0.0003, qualifies against 4 programs: True
760 of 1,000 right: 76.0%, 95% interval 73.3 to 78.5%
```

</div>

## Pasul 2 · Căutare

O căutare rulează programul de multe ori pe antrenare și validare și păstrează ce iese cel mai bine. Fiecare rulare e
un apel la model, deci o căutare are nevoie de un buget; costul fiecărui pas e numărat la pasul 3. Întâi punctul de
plecare, apoi cum folosește o căutare rulările, apoi trei optimizatoare și alegerea dintre ele.

### 2.1 Punctul de plecare

Linia de bază e programul de la pasul 1 așa cum e: instrucțiunea de un rând și niciun exemplu.
[`dspy.Evaluate`](https://dspy.ai/current/api/evaluation/Evaluate/) rulează un program pe un set de mesaje, în paralel, și raportează
media, aici acuratețea în procente pe cele 300 de mesaje de validare. Fiecare căutare e comparată cu această cifră.

```python
evaluate_val = dspy.Evaluate(devset=valset, metric=exact_match, num_threads=16, display_progress=False)

t = now()
baseline_val = evaluate_val(classify)
cost = {"Baseline: validation": spent(t)}
print(f"Baseline: {baseline_val.score:.1f}% on {len(valset)} validation messages")
```

<div class="nb-output" markdown="1">

```text
Baseline: 73.3% on 300 validation messages
```

</div>

### 2.2 Cum transformă o căutare rulările într-un prompt mai bun

În fond, orice optimizator face același lucru: rulează prompturi candidate pe exemple etichetate și folosește ce vede
ca să decidă ce încearcă sau ce păstrează mai departe. Diferă *ce* anume ia din aceste rulări
[[8]](https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts). Un scor spune care candidat a ieșit mai bine;
un diagnostic spune ce trebuie reparat:

```mermaid
flowchart LR
  R("“the card payment<br/>exchange rate is wrong”<br/>răspuns: exchange_rate"):::data
  R --> S("Scor: 0"):::bad -->|clasează promptul| C("Compară<br/>candidații"):::prompt
  R --> D("Diagnostic: o plângere<br/>despre o plată cu cardul"):::bad -->|sugerează o modificare| E("Regulă pentru<br/>instrucțiune"):::prompt
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

(Mesajul e din setul de test; răspunsul greșit e inventat, ca să arate ideea. Intenția corectă e
`card_payment_wrong_exchange_rate`.)

Cele trei optimizatoare de mai jos diferă tocmai prin asta: cum influențează ce se vede la rularea programului
următorul candidat?

```mermaid
flowchart LR
  E1("Rulări reușite"):::data --> O1("BootstrapRS"):::step --> R1("Exemple"):::good
  E2("Scorurile<br/>combinațiilor"):::data --> O2("MIPROv2"):::step --> R2("Instrucțiune<br/>+ exemple"):::good
  E3("Rulări + feedback"):::data --> O3("GEPA"):::step --> R3("Instrucțiune<br/>scrisă din nou"):::good
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

- **[BootstrapFewShotWithRandomSearch](https://dspy.ai/current/api/optimizers/BootstrapFewShotWithRandomSearch/)** transformă rulările
  reușite în exemple, încearcă mai multe seturi de exemple și îl păstrează pe cel cu scorul cel mai bun.
- **[MIPROv2](https://dspy.ai/current/api/optimizers/MIPROv2/)** scrie instrucțiuni candidate din ce știe despre date și despre program,
  apoi folosește scorurile ca să caute perechi formate dintr-o instrucțiune și un set de exemple.
- **[GEPA](https://dspy.ai/current/api/optimizers/GEPA/overview/)** citește rulările greșite împreună cu un feedback despre motivul
  greșelii și scrie din ele instrucțiuni noi. Poate păstra un candidat care e cel mai bun pe câteva mesaje, chiar dacă
  media lui e mai mică.

Schimbă părți diferite ale promptului, deci sunt strategii diferite, nu versiuni mai bune sau mai slabe ale aceleiași
idei.

### 2.3 Căutarea 1: rulările reușite devin exemple

Un mesaj etichetat spune care e intenția corectă; nu îi arată modelului o rulare rezolvată.
*[Bootstrapping](https://dspy.ai/current/diving-deeper/bootstrap-fewshot-family/)*-ul completează asta: rulează programul pe mesaje de
antrenare și păstrează ca exemple rulările acceptate de metrică (DSPy le numește demonstrații).

```mermaid
flowchart LR
  M("Mesaj de antrenare"):::data --> R("Rularea programului"):::step --> Q{"Corect?"}
  Q -->|da| D("Exemplu:<br/>mesaj → etichetă"):::good
  Q -->|nu| X("Aruncat"):::bad
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Pentru un singur pas, o rulare păstrată arată ca un mesaj etichetat. Într-un pipeline dă mai mult: exemple și pentru
pașii intermediari, pe care etichetele singure nu le au. O rulare păstrată e doar atât de bună cât metrica ce a
acceptat-o.

[`BootstrapFewShotWithRandomSearch`](https://dspy.ai/current/api/optimizers/BootstrapFewShotWithRandomSearch/) (pe scurt, BootstrapRS)
construiește astfel mai multe programe candidate și îl păstrează pe cel cu scorul cel mai bun pe validare:

```mermaid
flowchart LR
  T("Antrenare"):::data --> Z("Fără exemple"):::prompt
  T --> L("Doar mesaje<br/>etichetate"):::prompt
  T --> B("Bootstrap,<br/>în ordine"):::prompt
  T --> S("Bootstrap,<br/>amestecat × 6"):::prompt
  Z & L & B & S --> V("Fiecare notat<br/>pe validare"):::step --> K("Se păstrează<br/>cel mai bun"):::good
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Instrucțiunea rămâne aceeași. Scorurile decid ce candidat e păstrat; nu ghidează felul în care e construit următorul,
pentru că fiecare amestecare e aleatoare.

```python
import contextlib, io

t = now()
with contextlib.redirect_stdout(io.StringIO()):   # it prints every score; the table below shows them
    bootstrap_rs = dspy.BootstrapFewShotWithRandomSearch(
        metric=exact_match, max_bootstrapped_demos=4, max_labeled_demos=4, num_candidate_programs=6, num_threads=16)
    fewshot = bootstrap_rs.compile(classify, trainset=trainset, valset=valset)
cost["BootstrapRS: search"] = spent(t)

KINDS = {-3: "no examples", -2: "labelled messages only", -1: "bootstrapped, in order"}
pd.DataFrame([{"candidate": KINDS.get(c["seed"], f"bootstrapped, shuffle {c['seed'] + 1}"),
               "examples": len(c["program"].predictors()[0].demos),
               "validation accuracy (%)": round(c["score"], 1)} for c in fewshot.candidate_programs])
```

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>candidate</th>
      <th>examples</th>
      <th>validation accuracy (%)</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>0</th>
      <td>bootstrapped, shuffle 1</td>
      <td>4</td>
      <td>77.0</td>
    </tr>
    <tr>
      <th>1</th>
      <td>bootstrapped, shuffle 3</td>
      <td>4</td>
      <td>75.3</td>
    </tr>
    <tr>
      <th>2</th>
      <td>bootstrapped, shuffle 4</td>
      <td>4</td>
      <td>75.0</td>
    </tr>
    <tr>
      <th>3</th>
      <td>bootstrapped, shuffle 2</td>
      <td>4</td>
      <td>74.3</td>
    </tr>
    <tr>
      <th>4</th>
      <td>bootstrapped, shuffle 5</td>
      <td>4</td>
      <td>74.3</td>
    </tr>
    <tr>
      <th>5</th>
      <td>labelled messages only</td>
      <td>4</td>
      <td>74.0</td>
    </tr>
    <tr>
      <th>6</th>
      <td>bootstrapped, in order</td>
      <td>4</td>
      <td>73.7</td>
    </tr>
    <tr>
      <th>7</th>
      <td>no examples</td>
      <td>0</td>
      <td>73.3</td>
    </tr>
    <tr>
      <th>8</th>
      <td>bootstrapped, shuffle 6</td>
      <td>4</td>
      <td>73.3</td>
    </tr>
  </tbody>
</table>
</div>

</div>

### 2.4 Căutarea 2: instrucțiuni și exemple, împreună

[MIPROv2](https://dspy.ai/current/api/optimizers/MIPROv2/) [[2]](https://doi.org/10.18653/v1/2024.emnlp-main.525) schimbă și
instrucțiunea. Lucrează în trei etape [[5]](https://dspy.ai/current/api/optimizers/MIPROv2/): face prin bootstrapping mai multe seturi de
exemple (ca în Căutarea 1), propune mai multe instrucțiuni, apoi caută cea mai bună pereche.

**Propunerea instrucțiunilor.** Un model scrie instrucțiuni candidate din ce i se arată despre sarcină:

```mermaid
flowchart LR
  D("Rezumat al<br/>datelor"):::data --> P("Modelul care<br/>propune"):::step
  G("Programul"):::data --> P
  E("Exemple din<br/>bootstrapping"):::data --> P
  T("Un sfat de stil"):::data --> P
  P --> I("Lista de instrucțiuni,<br/>fixată înainte de căutare"):::prompt
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Sfatul e ales la întâmplare dintr-o listă scurtă („păstrează instrucțiunea clară și concisă”, „include o persona”,
...), ca lista să fie variată. Instrucțiunea originală rămâne în listă. Faptul că propunerile pornesc de la date
ajută; nu garantează că fiecare regulă propusă e corectă.

**Căutarea perechilor.** Un program candidat e o instrucțiune și un set de exemple, luate din cele două liste:

```mermaid
flowchart LR
  subgraph pools["Cele două liste"]
    direction TB
    IP("Instrucțiuni<br/>I1 · I2 · … · In"):::prompt
    DP("Seturi de exemple<br/>D1 · D2 · … · Dn"):::prompt
  end
  pools -->|câte unul din fiecare| C("Candidat<br/>I2 + D5"):::step --> S("Scor"):::good
  class pools box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Cu *n* instrucțiuni și *n* seturi de exemple există *n*² perechi, prea multe ca să fie notate toate pe 300 de
mesaje. O metodă de [optimizare bayesiană](https://en.wikipedia.org/wiki/Bayesian_optimization) alege următoarea
pereche de încercat. MIPROv2 folosește eșantionatorul
[TPE](https://optuna.readthedocs.io/en/stable/reference/samplers/generated/optuna.samplers.TPESampler.html) din
[Optuna](https://optuna.org/) (Tree-structured Parzen Estimator
[[10]](https://papers.nips.cc/paper_files/paper/2011/hash/86e8f7ab32cfd12577bc2619bc635690-Abstract.html)): împarte
perechile încercate până acum în cele cu scoruri bune și restul, și preferă perechi noi care seamănă cu primul grup,
nu cu al doilea:

$$a(x) = \frac{l(x)}{g(x)}$$

unde $$l(x)$$ arată cât de probabilă e perechea $$x$$ printre perechile bune, iar $$g(x)$$ printre celelalte.

```mermaid
flowchart LR
  H("Perechi încercate<br/>+ scoruri"):::data --> G("Grupul bun"):::good
  H --> B("Restul"):::bad
  G & B --> F("Se preferă<br/>l(x) / g(x) mare"):::prompt --> N("Următoarea<br/>pereche"):::step
  N -->|scor| H
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Scorurile decid care piese existente sunt încercate în continuare. Ele nu scriu text nou: o instrucțiune care lipsește
din listă nu poate fi găsită oricât ai căuta.

**Încercări ieftine, apoi o verificare completă.** Fiecare încercare își notează perechea pe un lot de 35 de mesaje
de validare. La câteva încercări, cea mai bună pereche de până atunci e notată pe toate cele 300, și doar un scor
complet mai bun înlocuiește programul returnat. Două perechi își pot schimba locurile între un lot mic și setul
întreg; de aceea există verificarea completă. `auto="medium"` stabilește numărul de candidați și de încercări;
modelul care propune instrucțiunile e tot Claude Haiku 5.5.

Aici jurnalul (logging-ul) DSPy e oprit: căutarea ar scrie un rând la fiecare încercare. Graficul de mai jos arată
aceleași încercări.

```python
dspy.disable_logging()

t = now()
mipro = dspy.MIPROv2(metric=exact_match, auto="medium", num_threads=16, seed=0)
optimized = mipro.compile(classify, trainset=trainset, valset=valset)
cost["MIPROv2: search"] = spent(t)
print(f"MIPROv2: {max(c['score'] for c in optimized.candidate_programs):.1f}% on validation, "
      f"with {len(optimized.predictors()[0].demos)} examples")
```

<div class="nb-output" markdown="1">

```text
MIPROv2: 77.0% on validation, with 4 examples
```

</div>

`optimized.trial_logs` păstrează fiecare încercare. Punctele albastre sunt perechi notate pe un lot de 35 de mesaje:
zgomotoase, pentru că un mesaj înseamnă aproape 3 puncte. Punctele portocalii sunt evaluările complete, pe toate cele
300 de mesaje de validare; prima e programul dinainte de optimizare.

```python
logs = optimized.trial_logs
batch = [(t, logs[t]["mb_score"]) for t in sorted(logs) if "mb_score" in logs[t]]
full = [(t, logs[t]["full_eval_score"]) for t in sorted(logs) if "full_eval_score" in logs[t]]

fig, ax = plt.subplots(figsize=(7, 3.4))
ax.scatter(*zip(*batch), s=30, color=BLUE, zorder=3, label="one pair, on 35 messages")
ax.plot(*zip(*full), color=ORANGE, lw=2, marker="o", ms=7, zorder=4, label=f"full evaluation, on {len(valset)} messages")
ax.axhline(full[0][1], color=MUTED, lw=1, ls="--", zorder=2)
ax.annotate("before optimization", (ax.get_xlim()[1], full[0][1]), xytext=(0, 4), textcoords="offset points",
            ha="right", va="bottom", color=MUTED, fontsize=9)
ax.set_xlabel("trial")
ax.set_ylabel("accuracy on validation (%)")
ax.legend(loc="lower right")
plt.show()
```

<div class="nb-output" markdown="1">

![Rezultatul celulei 40](/images/posts/dspy-prompt-search/cell-40-1.svg)

</div>

Instrucțiunile care au ajuns la o evaluare completă, cu scorul lor pe validare:

```python
import textwrap

seen, rows = set(), []
for c in optimized.candidate_programs:
    predictor = c["program"].predictors()[0]
    text = predictor.signature.instructions
    if text not in seen:
        seen.add(text)
        rows.append({"validation accuracy (%)": round(c["score"], 1), "examples": len(predictor.demos),
                     "instruction": textwrap.shorten(text, 160)})
pd.DataFrame(rows)
```

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>validation accuracy (%)</th>
      <th>examples</th>
      <th>instruction</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>0</th>
      <td>77.0</td>
      <td>4</td>
      <td>You are classifying a short, unedited customer...</td>
    </tr>
    <tr>
      <th>1</th>
      <td>76.3</td>
      <td>4</td>
      <td>Classify a customer message to a bank into one...</td>
    </tr>
    <tr>
      <th>2</th>
      <td>76.3</td>
      <td>4</td>
      <td>You are classifying a short, unedited customer...</td>
    </tr>
    <tr>
      <th>3</th>
      <td>75.3</td>
      <td>4</td>
      <td>You are an intent classifier for a digital ban...</td>
    </tr>
  </tbody>
</table>
</div>

</div>

**Aceeași căutare, fără exemple.** Exemplele adăugate de o căutare acoperă cel mult 4 din cele 77 de intenții și
lungesc fiecare apel. Cu `max_bootstrapped_demos=0` și `max_labeled_demos=0`, MIPROv2 caută doar instrucțiunea, cu
același număr de încercări; îi arată totuși modelului care propune câteva rulări reușite, ca să-și sprijine
instrucțiunile pe ele, apoi renunță la ele. Setul de selecție va arăta dacă exemplele ajută aici:

```python
t = now()
mipro_plain = dspy.MIPROv2(metric=exact_match, auto="medium", num_threads=16, seed=0,
                           max_bootstrapped_demos=0, max_labeled_demos=0)
instructed = mipro_plain.compile(classify, trainset=trainset, valset=valset)
cost["MIPROv2, no examples: search"] = spent(t)
print(f"MIPROv2, no examples: {max(c['score'] for c in instructed.candidate_programs):.1f}% on validation, "
      f"with {len(instructed.predictors()[0].demos)} examples")
```

<div class="nb-output" markdown="1">

```text
MIPROv2, no examples: 73.3% on validation, with 0 examples
```

</div>

### 2.5 Căutarea 3: învață din greșeli

Un scor îi spune căutării că un candidat a pierdut, nu și cum să-l repare. [GEPA](https://dspy.ai/current/api/optimizers/GEPA/overview/)
[[4]](https://arxiv.org/abs/2507.19457) citește chiar rulările greșite. Pentru fiecare, un model de *reflecție*
primește ce a văzut programul, ce a răspuns, un feedback despre ce a mers prost și instrucțiunea curentă, și scrie o
instrucțiune nouă:

```mermaid
flowchart LR
  subgraph rec["Ce citește modelul de reflecție"]
    direction TB
    I("Mesajul"):::data
    O("Răspunsul dat"):::bad
    F("Feedbackul"):::bad
    C("Instrucțiunea curentă"):::prompt
  end
  rec --> R("Modelul de<br/>reflecție"):::step --> N("Instrucțiune nouă"):::prompt --> E("Trebuie să treacă<br/>evaluarea"):::good
  class rec box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Feedbackul vine din metrică, deci metrica trebuie să întoarcă text pe lângă scor. Cea folosită aici spune ce intenție
era așteptată; una mai bogată ar putea spune și ce separă cele două intenții. Un feedback vag („greșit”) îl lasă pe
modelul de reflecție să ghicească motivul, iar un diagnostic greșit poate împinge căutarea spre o instrucțiune mai
proastă.

**Fiecare modificare trebuie să-și câștige locul.** GEPA rulează un program părinte pe un lot mic de mesaje de
antrenare, reflectează, scrie un copil și rulează copilul pe același lot. Doar un copil cu scor mai mare pe acel lot e
notat pe setul de validare și păstrat:

```mermaid
flowchart LR
  P("Părinte"):::prompt --> B("Rulare pe un lot<br/>de antrenare"):::step --> R("Reflecție,<br/>modificare"):::step --> C("Copil"):::prompt
  C --> G{"Mai bun pe<br/>același lot?"}
  G -->|da| V("Notat pe validare,<br/>păstrat"):::good
  G -->|nu| X("Aruncat"):::bad
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

**Păstrează specialiștii.** Următorul părinte nu e mereu candidatul cu cea mai bună medie. GEPA păstrează fiecare
candidat care e cel mai bun pe cel puțin un mesaj de validare (articolul numește acest set
[frontiera Pareto](https://en.wikipedia.org/wiki/Pareto_front)) și alege părinții dintre ei, mai des pe cei care sunt
cei mai buni pe mai multe mesaje. Un candidat care e singurul ce rezolvă câteva mesaje grele rămâne în joc. Programul
returnat la final e totuși cel cu cea mai bună medie.

Aici GEPA modifică doar instrucțiunea și lasă exemplele cum sunt (niciunul, pentru acest program). Modelul lui de
reflecție ar trebui să fie unul puternic, așa că notebook-ul folosește
[Claude Sonnet 5.5](https://platform.claude.com/docs/en/about-claude/models/overview) pentru reflecție și păstrează
Haiku 5.5 pentru program.

```python
def match_with_feedback(gold, pred, trace=None, pred_name=None, pred_trace=None):
    """Exact match, plus a sentence GEPA's reflection model can learn from."""
    answer = getattr(pred, "label", None)
    if answer == gold.label:
        return dspy.Prediction(score=1.0, feedback=f"Correct: the intent is {gold.label}.")
    return dspy.Prediction(score=0.0, feedback=(
        f"Wrong: the answer was {answer}, but the correct intent is {gold.label}. "
        f"Work out what in the message points to {gold.label} rather than {answer}."))

reflection_lm = dspy.LM("anthropic/claude-sonnet-5-5", num_retries=8)
MODELS.append(reflection_lm)

t = now()
gepa = dspy.GEPA(metric=match_with_feedback, auto="light", reflection_lm=reflection_lm,
                 num_threads=16, track_stats=True, seed=0)
evolved = gepa.compile(classify, trainset=trainset, valset=valset)
cost["GEPA: search"] = spent(t)
print(f"GEPA: {100 * max(evolved.detailed_results.val_aggregate_scores):.1f}% on validation")
```

<div class="nb-output" markdown="1">

```text
GEPA: 76.0% on validation
```

</div>

Fiecare candidat păstrat de GEPA, candidatul din care provine, scorul lui pe validare și pe câte mesaje de validare e
cel mai bun (inclusiv la egalitate):

```python
runs = evolved.detailed_results
best_on = [0] * len(runs.candidates)
for winners in runs.per_val_instance_best_candidates.values():
    for i in winners:
        best_on[i] += 1

pd.DataFrame([{"candidate": i, "parent": runs.parents[i], "validation accuracy (%)": round(100 * score, 1),
               "best on (messages)": best_on[i]} for i, score in enumerate(runs.val_aggregate_scores)])
```

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>candidate</th>
      <th>parent</th>
      <th>validation accuracy (%)</th>
      <th>best on (messages)</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>0</th>
      <td>0</td>
      <td>[None]</td>
      <td>73.3</td>
      <td>273</td>
    </tr>
    <tr>
      <th>1</th>
      <td>1</td>
      <td>[0]</td>
      <td>74.7</td>
      <td>277</td>
    </tr>
    <tr>
      <th>2</th>
      <td>2</td>
      <td>[1]</td>
      <td>76.0</td>
      <td>281</td>
    </tr>
    <tr>
      <th>3</th>
      <td>3</td>
      <td>[0]</td>
      <td>74.0</td>
      <td>275</td>
    </tr>
    <tr>
      <th>4</th>
      <td>4</td>
      <td>[0]</td>
      <td>74.7</td>
      <td>277</td>
    </tr>
    <tr>
      <th>5</th>
      <td>5</td>
      <td>[4]</td>
      <td>73.3</td>
      <td>273</td>
    </tr>
  </tbody>
</table>
</div>

</div>

```python
print("GEPA's instruction:\n")
print(textwrap.fill(evolved.predictors()[0].signature.instructions, 110))
```

<div class="nb-output" markdown="1">

```text
GEPA's instruction:

Task: Classify a single customer message sent to a bank into exactly one intent label from the BANKING77
intent set (77 fine-grained banking intents). Input is a field `text` containing the customer's message.
Output a single field `label` containing only the intent label string, in lowercase snake_case, exactly as it
appears in the BANKING77 label set (e.g., card_payment_fee_charged, card_linking, pending_transfer,
beneficiary_not_allowed). Do not invent labels, and do not output explanations or multiple labels.  General
strategy: 1. Read the message and identify the core problem or request (what the customer wants to do or what
went wrong), not just surface keywords. Many BANKING77 intents are near-neighbors, so distinguish them by the
specific situation. 2. List the two or three closest candidate intents and choose the one whose definition
best matches the specific situation. Prefer the most specific label that fits. 3. Do NOT let a salient noun
(e.g., 'cash machine', 'ATM', 'card', 'app') override the actual action or problem. The label is determined by
what the customer wants to DO or what went wrong. Example: 'Am I able to change my PIN at certain cash
machines?' is change_pin (the action is changing the PIN), NOT atm_support (which is about which ATMs are
supported or where to find them / general ATM availability). If the message is about changing, setting or
managing a PIN, choose change_pin even when ATMs are mentioned. Use atm_support only when the question is
about ATM availability/compatibility/locations with no other more specific action. 4. Questions about extra
costs/fees tied to a specific action map to that action's charge label. Example: 'Do I have to pay extra if I
use an international card to top up?' is top_up_by_card_charge. Top-up returned/sent back/reversed to the
account is top_up_reverted. 5. Return only the single best label.  Domain knowledge on commonly confused
intents (BANKING77): - Transfers: pending_transfer (transfer shows as pending / still processing),
transfer_not_received_by_recipient (money sent but recipient has not received it), failed_transfer (transfer
failed or errored), beneficiary_not_allowed (transfer rejected/blocked/not allowed/not cleared to a
beneficiary; e.g., 'My account transfer was not cleared' was labeled beneficiary_not_allowed), transfer_timing
(how long a transfer takes), cancel_transfer (customer wants to cancel a transfer), transfer_fee_charged
(unexpected fee on a transfer), declined_transfer, balance_not_updated_after_bank_transfer (balance has not
changed after a transfer), transfer_into_account (how to add/transfer money into the account),
receiving_money, top_up_* intents for top-ups. Use pending_transfer only when the message explicitly says
pending/waiting/still processing; 'not cleared/not allowed' phrasing leans toward beneficiary_not_allowed (or
failed_transfer/declined_transfer). - Card payments: card_payment_fee_charged (a fee was charged or asked
about for paying by card), card_payment_not_recognised (unknown card payment on statement),
card_payment_wrong_exchange_rate, declined_card_payment, pending_card_payment, reverted_card_payment. - Card
handling: card_linking (linking/connecting/adding an existing card to the app or account), activate_my_card,
card_arrival, card_delivery_estimate, lost_or_stolen_card, card_not_working, order_physical_card,
get_physical_card, get_disposable_virtual_card, virtual_card_not_working, card_acceptance,
supported_cards_and_currencies, disposable_card_limits, getting_spare_card, compromised_card,
visa_or_mastercard, apple_pay_or_google_pay, contactless_not_working, card_swallowed. - Cash/ATM: atm_support
(which ATMs/cash machines work, where to find them), cash_withdrawal_charge, cash_withdrawal_not_recognised,
declined_cash_withdrawal, wrong_amount_of_cash_received. - PIN/passcode/security: change_pin (change or set a
PIN, including at ATMs), pin_blocked (PIN locked after wrong attempts), passcode_forgotten,
lost_or_stolen_phone, unable_to_verify_identity, verify_my_identity, verify_source_of_funds,
why_verify_identity, edit_personal_details, terminate_account. - Top-ups: top_up_failed, top_up_reverted (top-
up returned/reversed/bounced back), top_up_limits, top_up_by_card_charge (fee for topping up by card),
top_up_by_cash_or_cheque, top_up_by_bank_transfer_charge, pending_top_up, top_up_not_recognised? (only use if
valid; otherwise closest valid label), topping_up_by_card (how to top up by card), automatic_top_up. -
Exchange/currency: exchange_rate, exchange_charge, exchange_via_app, fiat_currency_support, country_support. -
Other: refund_not_showing_up, request_refund, direct_debit_payment_not_recognised, extra_charge_on_statement,
balance_not_updated_after_cheque_or_cash_deposit, age_limit, cancel_transfer, edit_personal_details.  When the
message asks whether a fee exists for paying by card, use card_payment_fee_charged. When it asks how to
add/link a card in the app, use card_linking. Always return only the single best label.
```

</div>

### 2.6 Alegerea pe setul de selecție

Cele trei optimizatoare iau dovezi diferite din rulări și schimbă părți diferite ale promptului:

| | Folosește | Schimbă | Se potrivește când |
|---|---|---|---|
| BootstrapRS | rulările reușite | exemplele | modelul trebuie să vadă formatul sau stilul |
| MIPROv2 | scorurile perechilor instrucțiune + exemple | pe amândouă, din liste fixe | contează amândouă și există buget pentru multe încercări |
| GEPA | rulările greșite + feedback | textul instrucțiunii | greșelile pot fi explicate în cuvinte |

Ghidurile DSPy
[[7]](https://github.com/stanfordnlp/dspy/blob/c85fae85e5dbf504d7fe46042cd88b93e3787023/docs/docs/learn/optimization/optimizers.md)
adaugă câteva reguli practice: [BootstrapFewShot](https://dspy.ai/current/api/optimizers/BootstrapFewShot/) cu în jur de 10 exemple,
varianta cu căutare aleatoare cu 50 sau mai multe, MIPROv2 cu 200 sau mai multe și buget pentru cel puțin 40 de
încercări. Exemplele ajustate pe un set mic de antrenare tind să se potrivească prea mult pe el (overfitting), în timp
ce o instrucțiune rescrisă tinde să se transfere mai bine. Când limita e chiar modelul,
[BootstrapFinetune](https://dspy.ai/current/api/optimizers/BootstrapFinetune/) face fine-tuning unui model mai mic pe rulările bune ale
programului.

Fiecare căutare întoarce candidatul ei cu cel mai bun scor pe validare. Alegerea dintre ele, și față de linia de
bază, o face regula de la 1.5, pe cele 1.000 de mesaje de selecție, nefolosite de nicio căutare. Testul rămâne
neatins. Mai întâi fiecare program rulează pe setul de selecție. Aceste rulări, ca și cele de pe test, folosesc o
copie a modelului fără cache-ul DSPy: o căutare poate întoarce un program identic cu altul, iar fiecare trebuie
măsurat totuși pe propriile apeluri. Un răspuns care nu e una dintre cele 77 de etichete contează ca răspuns greșit,
iar codul afișează câte au fost.

```python
programs = {"Baseline": classify, "BootstrapRS": fewshot, "MIPROv2": optimized,
            "MIPROv2, no examples": instructed, "GEPA": evolved}
val_scores = {
    "Baseline": baseline_val.score,
    "BootstrapRS": max(c["score"] for c in fewshot.candidate_programs),
    "MIPROv2": max(c["score"] for c in optimized.candidate_programs),
    "MIPROv2, no examples": max(c["score"] for c in instructed.candidate_programs),
    "GEPA": 100 * max(evolved.detailed_results.val_aggregate_scores),
}

measured = lm.copy(cache=False)   # every program pays for, and is measured on, its own calls
MODELS.append(measured)

def answered(program):
    """The program for an evaluation: a reply outside the 77 labels gives no label (a wrong answer) instead of an
    error, which dspy.Evaluate would count towards stopping the run. Other errors (API, network) still stop it."""
    def run(**inputs):
        try:
            return program(**inputs)
        except dspy.AdapterParseError:
            return dspy.Prediction(label=None)
    return run

def no_label(result):
    return sum(label(pred) is None for _, pred, _ in result.results)

evaluate_selection = dspy.Evaluate(devset=selectset, metric=exact_match, num_threads=16, display_progress=False)
selection = {}
for name, program in programs.items():
    t = now()
    with dspy.context(lm=measured):
        selection[name] = evaluate_selection(answered(program))
    cost[f"{name}: selection"] = spent(t)
print("selection accuracy (%):", {name: round(r.score, 1) for name, r in selection.items()})
print("replies outside the 77 labels:", {name: no_label(r) for name, r in selection.items()})
```

<div class="nb-output" markdown="1">

```text
selection accuracy (%): {'Baseline': 74.6, 'BootstrapRS': 72.5, 'MIPROv2': 75.3, 'MIPROv2, no examples': 74.7, 'GEPA': 75.5}
replies outside the 77 labels: {'Baseline': 0, 'BootstrapRS': 0, 'MIPROv2': 0, 'MIPROv2, no examples': 0, 'GEPA': 0}
```

</div>

Apoi regula: fiecare program față de linia de bază, cu mesajele pe care le-a reparat și stricat și *p*-ul testului
McNemar:

```python
compared = len(programs) - 1
rows = []
for name in programs:
    fixed, broken = changes(selection["Baseline"], selection[name])
    base = name == "Baseline"
    rows.append({"program": name, "validation (%)": round(val_scores[name], 1),
                 "selection (%)": round(selection[name].score, 1), "fixed": len(fixed), "broken": len(broken),
                 "p": "" if base else f"{mcnemar_p(len(fixed), len(broken)):.4f}",
                 "qualifies": "" if base else ("yes" if qualifies(len(fixed), len(broken), compared) else "no")})
passed = [row["program"] for row in rows if row["qualifies"] == "yes"]
chosen = max(passed, key=lambda name: selection[name].score) if passed else "Baseline"

print(f"rule: more fixed than broken and p < 0.05 / {compared} = {0.05 / compared:.4f} · chosen: {chosen}")
pd.DataFrame(rows).set_index("program")
```

<div class="nb-output" markdown="1">

```text
rule: more fixed than broken and p < 0.05 / 4 = 0.0125 · chosen: Baseline
```

</div>

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>validation (%)</th>
      <th>selection (%)</th>
      <th>fixed</th>
      <th>broken</th>
      <th>p</th>
      <th>qualifies</th>
    </tr>
    <tr>
      <th>program</th>
      <th></th>
      <th></th>
      <th></th>
      <th></th>
      <th></th>
      <th></th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>Baseline</th>
      <td>73.3</td>
      <td>74.6</td>
      <td>0</td>
      <td>0</td>
      <td></td>
      <td></td>
    </tr>
    <tr>
      <th>BootstrapRS</th>
      <td>77.0</td>
      <td>72.5</td>
      <td>42</td>
      <td>63</td>
      <td>0.0504</td>
      <td>no</td>
    </tr>
    <tr>
      <th>MIPROv2</th>
      <td>77.0</td>
      <td>75.3</td>
      <td>54</td>
      <td>47</td>
      <td>0.5507</td>
      <td>no</td>
    </tr>
    <tr>
      <th>MIPROv2, no examples</th>
      <td>73.3</td>
      <td>74.7</td>
      <td>16</td>
      <td>15</td>
      <td>1.0000</td>
      <td>no</td>
    </tr>
    <tr>
      <th>GEPA</th>
      <td>76.0</td>
      <td>75.5</td>
      <td>54</td>
      <td>45</td>
      <td>0.4215</td>
      <td>no</td>
    </tr>
  </tbody>
</table>
</div>

</div>

## Pasul 3 · Livrare

Programul ales e acum înghețat: instrucțiunea, exemplele, modelul și metrica. Mai rămâne să fie verificat o dată pe
test, să i se calculeze costul, să fie pus în aplicație și evaluat din nou acolo.

### 3.1 Verificarea pe test

Cele 2.580 de mesaje de test nu au fost folosite de nicio căutare și de nicio alegere. Într-o aplicație, doar
programul ales e notat pe test; aici sunt notate toate cinci, ca să fie comparate metodele (alegerea e deja făcută).
Pentru fiecare: acuratețea cu intervalul ei de 95% și, față de linia de bază, mesajele reparate și stricate, cu
*p*-ul testului McNemar:

```python
evaluate_test = dspy.Evaluate(devset=testset, metric=exact_match, num_threads=16, display_progress=False)

results = {}
for name, program in programs.items():
    t = now()
    with dspy.context(lm=measured):   # without the cache, as on the selection set
        results[name] = evaluate_test(answered(program))
    cost[f"{name}: test"] = spent(t)
print("replies outside the 77 labels:", {name: no_label(r) for name, r in results.items()})

rows = []
for name in programs:
    fixed, broken = changes(results["Baseline"], results[name])
    low, high = wilson(sum(bool(score) for _, _, score in results[name].results), len(testset))
    rows.append({"program": name, "test (%)": round(results[name].score, 1),
                 "95% interval": f"{low:.1f} to {high:.1f}", "fixed": len(fixed), "broken": len(broken),
                 "p": "" if name == "Baseline" else f"{mcnemar_p(len(fixed), len(broken)):.4f}"})
print("chosen on the selection set:", chosen)
pd.DataFrame(rows).set_index("program")
```

<div class="nb-output" markdown="1">

```text
replies outside the 77 labels: {'Baseline': 0, 'BootstrapRS': 0, 'MIPROv2': 0, 'MIPROv2, no examples': 0, 'GEPA': 0}
chosen on the selection set: Baseline
```

</div>

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>test (%)</th>
      <th>95% interval</th>
      <th>fixed</th>
      <th>broken</th>
      <th>p</th>
    </tr>
    <tr>
      <th>program</th>
      <th></th>
      <th></th>
      <th></th>
      <th></th>
      <th></th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>Baseline</th>
      <td>76.6</td>
      <td>74.9 to 78.2</td>
      <td>0</td>
      <td>0</td>
      <td></td>
    </tr>
    <tr>
      <th>BootstrapRS</th>
      <td>76.3</td>
      <td>74.6 to 77.9</td>
      <td>102</td>
      <td>109</td>
      <td>0.6797</td>
    </tr>
    <tr>
      <th>MIPROv2</th>
      <td>76.7</td>
      <td>75.0 to 78.3</td>
      <td>128</td>
      <td>125</td>
      <td>0.9000</td>
    </tr>
    <tr>
      <th>MIPROv2, no examples</th>
      <td>76.6</td>
      <td>75.0 to 78.2</td>
      <td>18</td>
      <td>17</td>
      <td>1.0000</td>
    </tr>
    <tr>
      <th>GEPA</th>
      <td>78.0</td>
      <td>76.3 to 79.5</td>
      <td>123</td>
      <td>88</td>
      <td>0.0190</td>
    </tr>
  </tbody>
</table>
</div>

</div>

Cele trei seturi, unul lângă altul. Sunt eșantioane diferite, deci fiecare program are scoruri diferite pe fiecare;
contează dacă ordinea de pe selecție, care a făcut alegerea, se păstrează pe test:

```python
import numpy as np

names = list(programs)
y = np.arange(len(names))
sets = [(val_scores, "#b4b4b4", f"validation, {len(valset)} (inside each search)"),
        ({n: selection[n].score for n in names}, BLUE, f"selection, {len(selectset)} (made the choice)"),
        ({n: results[n].score for n in names}, ORANGE, f"test, {len(testset)} (scored once)")]
fig, ax = plt.subplots(figsize=(7, 4.8))
for k, (scores, colour, text) in enumerate(sets):
    bars = ax.barh(y + (k - 1) * 0.27, [scores[n] for n in names], height=0.25, color=colour, label=text)
    ax.bar_label(bars, fmt="%.1f", padding=3, color=INK, fontsize=8)
ax.set_yticks(y, names)
ax.invert_yaxis()
ax.set_xlim(0, 108)
ax.set_xticks(range(0, 101, 20))
ax.set_xlabel("accuracy (%)")
ax.grid(axis="y", visible=False)
ax.legend(loc="lower left", bbox_to_anchor=(0, 1.0))
plt.show()
```

<div class="nb-output" markdown="1">

![Rezultatul celulei 57](/images/posts/dspy-prompt-search/cell-57-1.svg)

</div>

Câteva dintre mesajele de test reparate de programul ales. Dacă a rămas linia de bază, e arătată în locul lui
căutarea cu cel mai bun scor pe test, doar ca să se vadă ce schimbă o căutare:

```python
shown = chosen if chosen != "Baseline" else max(names[1:], key=lambda n: results[n].score)
fixed, _ = changes(results["Baseline"], results[shown])
print(f"fixed by {shown}:")
pd.DataFrame([{"message": ex.text, "baseline": b, shown: o, "correct": ex.label} for ex, b, o in fixed[:6]])
```

<div class="nb-output" markdown="1">

```text
fixed by GEPA:
```

</div>

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>message</th>
      <th>baseline</th>
      <th>GEPA</th>
      <th>correct</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>0</th>
      <td>Why hasn't my card been delivered?</td>
      <td>card_delivery_estimate</td>
      <td>card_arrival</td>
      <td>card_arrival</td>
    </tr>
    <tr>
      <th>1</th>
      <td>I think something went wrong with my card deli...</td>
      <td>card_delivery_estimate</td>
      <td>card_arrival</td>
      <td>card_arrival</td>
    </tr>
    <tr>
      <th>2</th>
      <td>What is the tracking number for the card you s...</td>
      <td>card_delivery_estimate</td>
      <td>card_arrival</td>
      <td>card_arrival</td>
    </tr>
    <tr>
      <th>3</th>
      <td>I received my new card, but I don't see it in ...</td>
      <td>activate_my_card</td>
      <td>card_linking</td>
      <td>card_linking</td>
    </tr>
    <tr>
      <th>4</th>
      <td>The app doesn't show the card I received.</td>
      <td>card_arrival</td>
      <td>card_linking</td>
      <td>card_linking</td>
    </tr>
    <tr>
      <th>5</th>
      <td>how long does it take to post atm with drawl</td>
      <td>cash_withdrawal_not_recognised</td>
      <td>pending_cash_withdrawal</td>
      <td>pending_cash_withdrawal</td>
    </tr>
  </tbody>
</table>
</div>

</div>

### 3.2 Calculul costului

Sunt două costuri. Căutarea rulează o singură dată, offline; aplicația doar îi încarcă rezultatul:

```mermaid
flowchart TD
  subgraph compile["Compilare · o dată"]
    direction LR
    C1("Candidați"):::prompt --> L1("Bucla de căutare"):::step
  end
  compile --> J("Programul salvat<br/>instrucțiune + exemple"):::good
  subgraph serve["Servire · la fiecare cerere"]
    direction LR
    M("Mesaj"):::data --> P("Program"):::step --> A("Intenție"):::good
  end
  J --> serve
  class compile,serve box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Cât a costat aici fiecare pas, în apeluri la modele, tokeni și dolari:

```python
costs = pd.DataFrame(cost).T
costs.loc["Total"] = costs.sum()
costs.round(4)
```

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>calls</th>
      <th>from cache</th>
      <th>input tokens</th>
      <th>output tokens</th>
      <th>cost ($)</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>Baseline: validation</th>
      <td>304.0</td>
      <td>0.0</td>
      <td>792225.0</td>
      <td>6953.0</td>
      <td>0.0827</td>
    </tr>
    <tr>
      <th>BootstrapRS: search</th>
      <td>2457.0</td>
      <td>304.0</td>
      <td>6899214.0</td>
      <td>68788.0</td>
      <td>0.7243</td>
    </tr>
    <tr>
      <th>MIPROv2: search</th>
      <td>1715.0</td>
      <td>492.0</td>
      <td>5397804.0</td>
      <td>50811.0</td>
      <td>0.5652</td>
    </tr>
    <tr>
      <th>MIPROv2, no examples: search</th>
      <td>1563.0</td>
      <td>626.0</td>
      <td>4647711.0</td>
      <td>39868.0</td>
      <td>0.4847</td>
    </tr>
    <tr>
      <th>GEPA: search</th>
      <td>1550.0</td>
      <td>306.0</td>
      <td>6217305.0</td>
      <td>44935.0</td>
      <td>0.7291</td>
    </tr>
    <tr>
      <th>Baseline: selection</th>
      <td>1010.0</td>
      <td>0.0</td>
      <td>2626873.0</td>
      <td>24169.0</td>
      <td>0.2748</td>
    </tr>
    <tr>
      <th>BootstrapRS: selection</th>
      <td>1020.0</td>
      <td>0.0</td>
      <td>2838127.0</td>
      <td>23095.0</td>
      <td>0.2954</td>
    </tr>
    <tr>
      <th>MIPROv2: selection</th>
      <td>1003.0</td>
      <td>0.0</td>
      <td>3167062.0</td>
      <td>25126.0</td>
      <td>0.3293</td>
    </tr>
    <tr>
      <th>MIPROv2, no examples: selection</th>
      <td>1011.0</td>
      <td>0.0</td>
      <td>2630823.0</td>
      <td>23624.0</td>
      <td>0.2749</td>
    </tr>
    <tr>
      <th>GEPA: selection</th>
      <td>1018.0</td>
      <td>0.0</td>
      <td>4523311.0</td>
      <td>32429.0</td>
      <td>0.4685</td>
    </tr>
    <tr>
      <th>Baseline: test</th>
      <td>2615.0</td>
      <td>0.0</td>
      <td>6810001.0</td>
      <td>59121.0</td>
      <td>0.7106</td>
    </tr>
    <tr>
      <th>BootstrapRS: test</th>
      <td>2643.0</td>
      <td>0.0</td>
      <td>7365935.0</td>
      <td>56162.0</td>
      <td>0.7647</td>
    </tr>
    <tr>
      <th>MIPROv2: test</th>
      <td>2602.0</td>
      <td>0.0</td>
      <td>8232281.0</td>
      <td>59105.0</td>
      <td>0.8528</td>
    </tr>
    <tr>
      <th>MIPROv2, no examples: test</th>
      <td>2611.0</td>
      <td>0.0</td>
      <td>6794257.0</td>
      <td>58700.0</td>
      <td>0.7088</td>
    </tr>
    <tr>
      <th>GEPA: test</th>
      <td>2602.0</td>
      <td>0.0</td>
      <td>11525723.0</td>
      <td>72431.0</td>
      <td>1.1888</td>
    </tr>
    <tr>
      <th>Total</th>
      <td>25724.0</td>
      <td>1728.0</td>
      <td>80468652.0</td>
      <td>645317.0</td>
      <td>8.4545</td>
    </tr>
  </tbody>
</table>
</div>

</div>

Căutarea se plătește o dată. Promptul se plătește la fiecare mesaj, iar exemplele adăugate de o căutare îl lungesc.
Pe mesaj de test, pentru fiecare program:

```python
per_message = pd.DataFrame({
    name: {"input tokens per message": cost[f"{name}: test"]["input tokens"] / len(testset),
           "$ per 1,000 messages": 1000 * cost[f"{name}: test"]["cost ($)"] / len(testset)}
    for name in programs
}).T
per_message.round(4)
```

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>input tokens per message</th>
      <th>$ per 1,000 messages</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>Baseline</th>
      <td>2639.5353</td>
      <td>0.2754</td>
    </tr>
    <tr>
      <th>BootstrapRS</th>
      <td>2855.0136</td>
      <td>0.2964</td>
    </tr>
    <tr>
      <th>MIPROv2</th>
      <td>3190.8066</td>
      <td>0.3305</td>
    </tr>
    <tr>
      <th>MIPROv2, no examples</th>
      <td>2633.4329</td>
      <td>0.2747</td>
    </tr>
    <tr>
      <th>GEPA</th>
      <td>4467.3345</td>
      <td>0.4608</td>
    </tr>
  </tbody>
</table>
</div>

</div>

Pentru $$N$$ cereri:

$$C_\text{total} = C_\text{căutare} + N \cdot c_\text{cerere}$$

O căutare mai scumpă poate merita dacă găsește un program mai bun sau mai ieftin pe cerere; un prompt mai lung costă
mai mult la fiecare cerere [[8]](https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts).

### 3.3 Salvare și încărcare în aplicație

Rezultatul unei căutări sunt date, nu cod: instrucțiunea și exemplele, salvate ca JSON
([Saving and loading](https://dspy.ai/current/diving-deeper/saving-and-loading/) în documentația DSPy). Încărcate într-un
`dspy.Predict(Intent)` nou, refac programul ales, fără o nouă căutare.

```python
programs[chosen].save("banking77-intent.json")
size_kb = os.path.getsize("banking77-intent.json") / 1024
print(f"{chosen} saved to banking77-intent.json ({size_kb:.1f} KB)")

reloaded = dspy.Predict(Intent)
reloaded.load("banking77-intent.json")
message = "I ordered my card two weeks ago and it still hasn't come"
print(message, "->", reloaded(text=message).label)
```

<div class="nb-output" markdown="1">

```text
Baseline saved to banking77-intent.json (0.5 KB)
```

</div>

<div class="nb-output" markdown="1">

```text
I ordered my card two weeks ago and it still hasn't come -> card_delivery_estimate
```

</div>

Într-o aplicație, acesta e tot codul:

```python
import dspy
from intents import Intent              # aceeași semnătură ca în acest notebook

dspy.configure(lm=dspy.LM("anthropic/claude-haiku-5-5", reasoning_effort="low"))   # ca la căutare
classify = dspy.Predict(Intent)
classify.load("banking77-intent.json")   # instrucțiunea și exemplele găsite de căutare

def route(message: str) -> str:
    return classify(text=message).label
```

Căutarea se rulează din nou când se schimbă modelul, intențiile sau metrica, ori când mesajele nu mai seamănă cu
exemplele. Noul program trece apoi din nou prin pașii 2 și 3 și e verificat pe mesaje de test noi.

### 3.4 Folosire fără DSPy

Acesta e al doilea fel din *Ce iese și unde e nevoie de DSPy*. Ce trimite DSPy modelului sunt mesaje de chat obișnuite: un text de sistem cu instrucțiunea, cele 77 de etichete
permise și formatul răspunsului; fiecare exemplu ca o replică a utilizatorului și una a asistentului; apoi mesajul
nou. Le scrie [adaptorul](https://dspy.ai/current/diving-deeper/adapters/); când nu e configurat altul, DSPy 3.5 folosește
[`XMLAdapter`](https://dspy.ai/current/api/adapters/XMLAdapter/), care cere răspunsul între tag-urile `<label>`. Generate o dată din
programul salvat, cu un marcaj în locul mesajului, devin un prompt pe care îl poate trimite orice framework.
Verificarea de la final îl compară cu mesajele pe care le trimite chiar DSPy pentru un mesaj nou:

```python
adapter = dspy.settings.adapter or dspy.XMLAdapter()   # the format of the calls above
rendered = adapter.format(reloaded.signature, reloaded.demos, {"text": "<<MESSAGE>>"})

exported = {
    "model": "claude-haiku-5-5",
    "effort": EFFORT,
    "system": rendered.system,
    "messages": [{"role": m.role, "content": m.text} for m in rendered.messages],
}
assert exported["messages"][-1]["content"].count("<<MESSAGE>>") == 1
with open("banking77-intent.prompt.json", "w") as f:
    json.dump(exported, f, indent=1)
print(f"system text: {len(exported['system'])} characters; {len(reloaded.demos)} examples "
      f"({len(exported['messages']) - 1} turns); the last turn:\n")
print(exported["messages"][-1]["content"])

message = "My new card came but the chip does not work"   # new, so DSPy calls the model
reloaded(text=message)
sent = [(m["role"], m["content"]) for m in lm.history[-1]["messages"]]
filled = [("system", exported["system"])]
filled += [(m["role"], m["content"].replace("<<MESSAGE>>", message))
           for m in exported["messages"]]
print("\nsame messages as DSPy sends:", sent == filled)
```

<div class="nb-output" markdown="1">

```text
system text: 3953 characters; 0 examples (0 turns); the last turn:

<text>
<<MESSAGE>>
</text>

Output format (replace placeholders):
<label>
{label}        # note: the value you produce must exactly match (no extra characters) one of: activate_my_card; age_limit; apple_pay_or_google_pay; atm_support; automatic_top_up; balance_not_updated_after_bank_transfer; balance_not_updated_after_cheque_or_cash_deposit; beneficiary_not_allowed; cancel_transfer; card_about_to_expire; card_acceptance; card_arrival; card_delivery_estimate; card_linking; card_not_working; card_payment_fee_charged; card_payment_not_recognised; card_payment_wrong_exchange_rate; card_swallowed; cash_withdrawal_charge; cash_withdrawal_not_recognised; change_pin; compromised_card; contactless_not_working; country_support; declined_card_payment; declined_cash_withdrawal; declined_transfer; direct_debit_payment_not_recognised; disposable_card_limits; edit_personal_details; exchange_charge; exchange_rate; exchange_via_app; extra_charge_on_statement; failed_transfer; fiat_currency_support; get_disposable_virtual_card; get_physical_card; getting_spare_card; getting_virtual_card; lost_or_stolen_card; lost_or_stolen_phone; order_physical_card; passcode_forgotten; pending_card_payment; pending_cash_withdrawal; pending_top_up; pending_transfer; pin_blocked; receiving_money; Refund_not_showing_up; request_refund; reverted_card_payment?; supported_cards_and_currencies; terminate_account; top_up_by_bank_transfer_charge; top_up_by_card_charge; top_up_by_cash_or_cheque; top_up_failed; top_up_limits; top_up_reverted; topping_up_by_card; transaction_charged_twice; transfer_fee_charged; transfer_into_account; transfer_not_received_by_recipient; transfer_timing; unable_to_verify_identity; verify_my_identity; verify_source_of_funds; verify_top_up; virtual_card_not_working; visa_or_mastercard; why_verify_identity; wrong_amount_of_cash_received; wrong_exchange_rate_for_cash_withdrawal
</label>

Use this format for text outputs. Put field tags on separate lines. Write string values literally, without XML or JSON escaping.
```

</div>

<div class="nb-output" markdown="1">

```text
same messages as DSPy sends: True
```

</div>

Partea aplicației nu importă DSPy. Citește fișierul, pune mesajul în locul marcajului, trimite mesajele cu clientul
furnizorului (aici [SDK-ul Python al Anthropic](https://github.com/anthropics/anthropic-sdk-python); orice API de
chat primește același text de sistem și aceleași replici) și citește eticheta dintre tag-uri:

```python
import re
import anthropic

exported = json.load(open("banking77-intent.prompt.json"))
client = anthropic.Anthropic(max_retries=8)   # the key comes from ANTHROPIC_API_KEY
ANSWER = re.compile(r"<label>\s*(.*?)\s*</label>", re.S)

def classify_plain(message):
    """The chosen prompt, sent without DSPy: the label (or None) and the full reply."""
    messages = [dict(m) for m in exported["messages"]]
    messages[-1]["content"] = messages[-1]["content"].replace("<<MESSAGE>>", message)
    reply = client.messages.create(
        model=exported["model"], max_tokens=4096,
        thinking={"type": "adaptive"}, output_config={"effort": exported["effort"]},   # as DSPy sent them
        system=exported["system"], messages=messages)
    text = "".join(block.text for block in reply.content if block.type == "text")
    found = ANSWER.search(text)
    return (found.group(1) if found else None), reply

answer, reply = classify_plain("My PIN is blocked, what do I do?")
print(answer, "· tokens in / out:", reply.usage.input_tokens, "/", reply.usage.output_tokens)
```

<div class="nb-output" markdown="1">

```text
pin_blocked · tokens in / out: 2583 / 16
```

</div>

### 3.5 Evaluarea acolo unde rulează

Programul e verificat din nou oriunde e pus, pe trei niveluri. Primul încape în acest notebook; celelalte două au
nevoie de conversațiile și jurnalele echipei.

```mermaid
flowchart LR
  alone("1 · Pasul singur<br/>mesaje de test"):::step --> whole("2 · Agentul întreg<br/>conversații de test"):::step --> live("3 · În producție<br/>un eșantion etichetat"):::step
  live -.->|derivă, intenții noi| again("Pașii 1–3 din nou"):::prompt
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

Ce se măsoară la fiecare nivel:

| Nivel | Criteriu | Ce arată | Unde |
|---|---|---|---|
| Pas | Acuratețe | ponderea mesajelor de test cu eticheta corectă | 3.1 cu DSPy, mai jos fără |
| Pas | Răspunsuri valide | ponderea răspunsurilor care numesc una din cele 77 de intenții; pentru restul, codul are nevoie de o variantă de rezervă | mai jos |
| Pas | Acord cu DSPy | ponderea mesajelor de test la care promptul simplu dă eticheta lui DSPy; verifică exportul | mai jos |
| Pas | Intenții confundate | perechile de intenții amestecate cel mai des: exemple lipsă sau două intenții care se suprapun | mai jos |
| Pas | Cost pe mesaj | tokenii de intrare și de ieșire, înmulțiți cu prețul | 3.2, mai jos |
| Pas | Latență | secunde pe apel: mediana și cele mai lente 5% | mai jos |
| Agent | Handlerul corect | ponderea conversațiilor de test care ajung la handlerul căruia îi aparțin | conversațiile de test ale echipei |
| Agent | Sarcină rezolvată | ponderea conversațiilor încheiate corect, după definiția echipei | la fel |
| Agent | Predări către un om | ponderea conversațiilor date mai departe unui om | la fel |
| Agent | Cost și timp pe conversație | toate apelurile din conversație, nu doar routerul | la fel |
| Producție | Acuratețe pe un eșantion | oamenii etichetează un eșantion de mesaje reale, de exemplu săptămânal; o scădere clară sub scorul de test arată că mesajele s-au schimbat | jurnalele |
| Producție | Cereri de un fel nou | mesaje reale etichetate de oameni ca niciuna din cele 77 de intenții; când se înmulțesc, se adaugă o intenție și se reiau pașii 1–3 | jurnalele |

Nivelul pasului, fără DSPy, pe aceleași 2.580 de mesaje de test (câte 16 apeluri deodată, cum le-a făcut
`dspy.Evaluate` la 3.1):

```python
import time
from concurrent.futures import ThreadPoolExecutor

PRICE = {"input": 0.10, "output": 0.50}   # $ per million tokens, Claude Haiku 5.5

def run_one(example):
    start = time.perf_counter()
    answer, reply = classify_plain(example.text)
    return {"text": example.text, "gold": example.label, "plain": answer,
            "seconds": time.perf_counter() - start,
            "input tokens": reply.usage.input_tokens,
            "output tokens": reply.usage.output_tokens}

with ThreadPoolExecutor(max_workers=16) as pool:
    plain = pd.DataFrame(pool.map(run_one, testset))

dspy_rows = results[chosen].results   # the chosen program's test run with DSPy (3.1)
assert [ex.text for ex, _, _ in dspy_rows] == list(plain["text"])
plain["dspy"] = [label(pred) for _, pred, _ in dspy_rows]
plain_cost = (PRICE["input"] * plain["input tokens"].sum()
              + PRICE["output"] * plain["output tokens"].sum()) / 1e6
dspy_cost = cost[f"{chosen}: test"]

print(f"agreement with DSPy: {100 * (plain['plain'] == plain['dspy']).mean():.1f}%")
print(f"latency without DSPy: median {plain['seconds'].median():.2f} s, "
      f"slowest 5% above {plain['seconds'].quantile(0.95):.2f} s")
pd.DataFrame({
    f"{chosen} with DSPy (3.1)": {
        "accuracy (%)": results[chosen].score,
        "valid answers (%)": 100 * plain["dspy"].isin(LABELS).mean(),
        "input tokens per message": dspy_cost["input tokens"] / len(testset),
        "$ per 1,000 messages": 1000 * dspy_cost["cost ($)"] / len(testset)},
    "plain prompt, no DSPy": {
        "accuracy (%)": 100 * (plain["plain"] == plain["gold"]).mean(),
        "valid answers (%)": 100 * plain["plain"].isin(LABELS).mean(),
        "input tokens per message": plain["input tokens"].mean(),
        "$ per 1,000 messages": 1000 * plain_cost / len(testset)},
}).round(2)
```

<div class="nb-output" markdown="1">

```text
agreement with DSPy: 96.4%
latency without DSPy: median 0.53 s, slowest 5% above 0.73 s
```

</div>

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th>Baseline with DSPy (3.1)</th>
      <th>plain prompt, no DSPy</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>accuracy (%)</th>
      <td>76.59</td>
      <td>76.05</td>
    </tr>
    <tr>
      <th>valid answers (%)</th>
      <td>100.00</td>
      <td>99.88</td>
    </tr>
    <tr>
      <th>input tokens per message</th>
      <td>2639.54</td>
      <td>2586.13</td>
    </tr>
    <tr>
      <th>$ per 1,000 messages</th>
      <td>0.28</td>
      <td>0.27</td>
    </tr>
  </tbody>
</table>
</div>

</div>

Intențiile pe care promptul simplu le confundă cel mai des:

```python
wrong = plain[plain["plain"] != plain["gold"]]
print(len(wrong), "of", len(plain), "test messages wrong without DSPy")
pairs = wrong.groupby(["gold", "plain"]).size().sort_values(ascending=False)
pairs.head(8).rename("messages").to_frame()
```

<div class="nb-output" markdown="1">

```text
618 of 2580 test messages wrong without DSPy
```

</div>

<div class="nb-output nb-html">

<div>

<table border="1" class="dataframe">
  <thead>
    <tr style="text-align: right;">
      <th></th>
      <th></th>
      <th>messages</th>
    </tr>
    <tr>
      <th>gold</th>
      <th>plain</th>
      <th></th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th>get_physical_card</th>
      <th>change_pin</th>
      <td>22</td>
    </tr>
    <tr>
      <th>card_arrival</th>
      <th>card_delivery_estimate</th>
      <td>16</td>
    </tr>
    <tr>
      <th>getting_spare_card</th>
      <th>order_physical_card</th>
      <td>15</td>
    </tr>
    <tr>
      <th>declined_cash_withdrawal</th>
      <th>cash_withdrawal_not_recognised</th>
      <td>12</td>
    </tr>
    <tr>
      <th>top_up_by_bank_transfer_charge</th>
      <th>transfer_fee_charged</th>
      <td>12</td>
    </tr>
    <tr>
      <th>get_disposable_virtual_card</th>
      <th>disposable_card_limits</th>
      <td>11</td>
    </tr>
    <tr>
      <th>reverted_card_payment?</th>
      <th>declined_card_payment</th>
      <td>11</td>
    </tr>
    <tr>
      <th>direct_debit_payment_not_recognised</th>
      <th>card_payment_not_recognised</th>
      <td>10</td>
    </tr>
  </tbody>
</table>
</div>

</div>

Ambele coloane trimit aceleași mesaje aceluiași model (verificat la 3.4), deci o diferență mare între ele ar indica o
greșeală în export sau în citirea răspunsului. Nivelurile agentului și producției folosesc celelalte rânduri ale
tabelului, pe conversațiile și jurnalele echipei.

## Concluzii

- **Regula contează mai mult decât optimizatorul.** Pe cele 300 de mesaje de validare, BootstrapRS și MIPROv2 au
  ajuns amândouă la 77,0%, față de 73,3% pentru programul de pornire. Pe cele 1.000 de mesaje de selecție, nicio căutare nu a
  reparat clar mai multe mesaje decât a stricat: BootstrapRS a coborât la 72,5% (42 reparate, 63 stricate), MIPROv2 a
  ajuns la 75,3% față de 74,6% (*p* = 0,55). Cel mai bun dintre multe încercări pe un set mic e un scor optimist; un
  set pe care nu l-a folosit nicio căutare spune dacă câștigul e real.
- **Programul de pornire a rămas, iar testul confirmă.** Pe cele 2.580 de mesaje de test, el a obținut 76,6% (74,9
  până la 78,2%), iar BootstrapRS, MIPROv2 și MIPROv2 fără exemple au fost la cel mult 0,3 puncte de el. GEPA a obținut
  78,0% (123 reparate, 88 stricate, *p* = 0,019): un indiciu, nevăzut pe selecție (75,5% față de 74,6%, *p* = 0,42).
  Dacă GEPA ar fi ales acum, testul ar deveni setul care alege; pasul următor e o căutare nouă sau date noi, judecate
  după aceeași regulă.
- **Un prompt mai bun poate costa mai mult.** Instrucțiunea lungă a lui GEPA crește intrarea de la 2.640 la 4.467 de
  tokeni pe mesaj: 0,46 \$ în loc de 0,28 \$ la 1.000 de mesaje. Exemplele lui MIPROv2 adaugă o cincime.
- **Rezultatul nu are nevoie de DSPy.** Exportat ca prompt simplu și trimis cu clientul Anthropic, programul de
  pornire a obținut 76,05% pe test față de 76,59% prin DSPy, a dat aceeași etichetă pentru 96,4% dintre mesaje și a răspuns în
  0,53 s (mediana).
- **Verificarea e ieftină.** Cele patru căutări și evaluarea a cinci programe pe 300 + 1.000 + 2.580 de mesaje au
  costat 8,45 \$ cu Haiku 5.5; căutările au fost 2,50 \$ din total. Seturile de selecție și de test și regula rămân,
  așa că o căutare poate rula din nou când se schimbă modelul, intențiile sau mesajele.

## Referințe

1. Khattab O., Singhvi A., Maheshwari P., et al. DSPy: Compiling Declarative Language Model Calls into
   Self-Improving Pipelines. arXiv:2310.03714, 2023. [https://arxiv.org/abs/2310.03714](https://arxiv.org/abs/2310.03714)
2. Opsahl-Ong K., Ryan M. J., Purtell J., Broman D., Potts C., Zaharia M., Khattab O. Optimizing Instructions and
   Demonstrations for Multi-Stage Language Model Programs. EMNLP 2024.
   [https://doi.org/10.18653/v1/2024.emnlp-main.525](https://doi.org/10.18653/v1/2024.emnlp-main.525)
3. Casanueva I., Temčinas T., Gerz D., Henderson M., Vulić I. Efficient Intent Detection with Dual Sentence
   Encoders. NLP4ConvAI 2020. [https://doi.org/10.18653/v1/2020.nlp4convai-1.5](https://doi.org/10.18653/v1/2020.nlp4convai-1.5)
4. Agrawal L. A., Tan S., Soylu D., et al. GEPA: Reflective Prompt Evolution Can Outperform Reinforcement Learning.
   arXiv:2507.19457, 2025. [https://arxiv.org/abs/2507.19457](https://arxiv.org/abs/2507.19457)
5. Documentația DSPy: MIPROv2. [https://dspy.ai/current/api/optimizers/MIPROv2/](https://dspy.ai/current/api/optimizers/MIPROv2/)
6. Documentația DSPy: Optimization in DSPy. Pagina nu mai e pe dspy.ai; sursa ei din repository-ul DSPy:
   [github.com/stanfordnlp/dspy/…/learn/optimization/overview.md](https://github.com/stanfordnlp/dspy/blob/0ccdb1415caefc9a0d10adf98cd4a2d74387ce4a/docs/docs/learn/optimization/overview.md)
7. Documentația DSPy: Optimizers (sursa din repository-ul DSPy:
   [github.com/stanfordnlp/dspy/…/learn/optimization/optimizers.md](https://github.com/stanfordnlp/dspy/blob/c85fae85e5dbf504d7fe46042cd88b93e3787023/docs/docs/learn/optimization/optimizers.md))
   și Choosing an optimizer ([https://dspy.ai/current/diving-deeper/choosing-an-optimizer/](https://dspy.ai/current/diving-deeper/choosing-an-optimizer/)).
8. Benveniste D. How DSPy Searches for Better Prompts. The AiEdge Newsletter, 30 noiembrie 2026.
   [https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts](https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts)
   Felul în care sunt comparate aici căutările (2.2–2.5) și stilul diagramelor urmează acest articol.
9. Zheng L., Chiang W.-L., Sheng Y., et al. Judging LLM-as-a-Judge with MT-Bench and Chatbot Arena. NeurIPS 2023.
   [https://arxiv.org/abs/2306.05685](https://arxiv.org/abs/2306.05685)
10. Bergstra J., Bardenet R., Bengio Y., Kégl B. Algorithms for Hyper-Parameter Optimization. NeurIPS 2011.
   [https://papers.nips.cc/paper_files/paper/2011/hash/86e8f7ab32cfd12577bc2619bc635690-Abstract.html](https://papers.nips.cc/paper_files/paper/2011/hash/86e8f7ab32cfd12577bc2619bc635690-Abstract.html)
11. Erik S., Zhang B. Building effective agents. Anthropic, 19 decembrie 2024.
   [https://www.anthropic.com/research/building-effective-agents](https://www.anthropic.com/research/building-effective-agents)
12. McNemar Q. Note on the Sampling Error of the Difference Between Correlated Proportions or Percentages.
   Psychometrika 12, 153–157, 1947. [https://doi.org/10.1007/BF02295996](https://doi.org/10.1007/BF02295996)
13. Dietterich T. G. Approximate Statistical Tests for Comparing Supervised Classification Learning Algorithms.
   Neural Computation 10, 1895–1923, 1998.
   [https://doi.org/10.1162/089976698300017197](https://doi.org/10.1162/089976698300017197)
14. Wilson E. B. Probable Inference, the Law of Succession, and Statistical Inference. Journal of the American
   Statistical Association 22, 209–212, 1927.
   [https://doi.org/10.1080/01621459.1927.10502953](https://doi.org/10.1080/01621459.1927.10502953)
{% endraw %}
