---
title: "Using DSPy to search for better prompts"
date: 2026-12-12 10:00:00+0200
excerpt: "Instead of tuning a prompt by hand, give DSPy a program, data and a metric, and let it search. Three optimizers on 77 banking intents, the cost of each, and where the result fits in an agent."
ref: dspy-prompt-search
categories: [Large Language Models]
tags: [dspy, prompt-optimization, llm]
header:
  teaser: posts/dspy-prompt-search/thumbnail.svg
notebook: notebooks/dspy-prompt-search.ipynb
colab: https://colab.research.google.com/github/Ceachi/Ceachi.github.io/blob/main/notebooks/dspy-prompt-search.ipynb
---

{% include custom/notebook-badges.html %}

{% raw %}
<div class="notice--info" markdown="1">
**In short**

- **In an agent:** the router that sends each customer message to the right handler is one prompt among several.
  This notebook improves that step; the same three steps fit the agent's other prompts.
- **The problem:** in an application, a prompt is a hand-written string, tuned by trial and error, with no number
  that says whether a change made it better.
- **[DSPy](https://dspy.ai/)** describes each call to a language model as a small program (inputs, outputs, a
  module) and writes the prompt itself. With labelled examples and a metric, an optimizer searches the prompt's
  instruction and examples; the model's weights do not change. DSPy is needed for the search; the application can
  keep it or send the prompt it found with any client.
- **Three steps:** *prepare* (a step with a clear input and output, labelled examples split into train,
  validation, selection and test sets, a metric, and the rule that will choose the winner), *search* (optimizers
  try prompts on train and validation; the rule chooses on the selection set, against the starting prompt),
  *ship* (check the choice once on test, save it, put it in the application, with DSPy or as a plain prompt, and
  evaluate it again there).
- **Here:** 77 banking intents and three searches,
  [BootstrapFewShotWithRandomSearch](https://dspy.ai/current/api/optimizers/BootstrapFewShotWithRandomSearch/),
  [MIPROv2](https://dspy.ai/current/api/optimizers/MIPROv2/) (also without examples) and [GEPA](https://dspy.ai/current/api/optimizers/GEPA/overview/),
  compared on the same 2,580 test messages, with the cost of every step.
- **Result:** no search beat the starting prompt clearly on the selection set, so the rule kept it: 76.6% on test.
  GEPA came closest (78.0% on test, *p* = 0.019, above the 0.0125 the rule asks for) with a prompt that costs 1.7
  times as much per message. The run cost \$8.45.
</div>

This notebook is a reference for DSPy: where the step it improves sits in an agent, the problem it solves, the ideas
it is built on, and the three steps from a task to an application (prepare, search, ship), each done on a real task
with its code, outputs and cost, up to using the result without DSPy and evaluating it where it runs.

## Where the step sits in an agent

Agentic systems, whatever the model provider or framework, are built from the same parts: a model that can call
tools (search, databases, APIs), some memory or state, and code around them. Some steps follow paths fixed in code;
in others the model chooses the next tool itself and loops until the task is done
[[11]](https://www.anthropic.com/research/building-effective-agents). The colours mean the same in every diagram:
blue for data, yellow for parts of a prompt, orange for a step or a call to a model, green for a result, pink for a
failure. Here each yellow box is a prompt: a step with an input and an output.

```mermaid
flowchart LR
  req("Request"):::data --> router("Router"):::prompt --> agentloop
  subgraph agentloop["Agent loop"]
    direction TB
    decide("Model decides"):::prompt -->|tool call| tools("Tools, APIs"):::step
    tools -->|result| decide
  end
  memory[("Memory, state")]:::data -.- agentloop
  agentloop --> check("Check the answer"):::prompt --> answer("Answer"):::good
  class agentloop box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

This notebook builds one of those prompts: the router. It reads each customer message once, at the start, and
decides where it goes. Routing suits tasks whose categories are distinct and better handled separately, when the
classification itself can be done accurately [[11]](https://www.anthropic.com/research/building-effective-agents).
In a bank's system:

```mermaid
flowchart LR
  msg("Customer message"):::data --> intent("Intent program<br/>banking77-intent.json"):::prompt
  intent -->|one of 77 labels| handlers{"Label to handler<br/>a table in code"}:::step
  handlers -->|"card_arrival, ..."| cards("Cards agent"):::step
  handlers -->|"exchange_rate, ..."| payments("Payments agent"):::step
  handlers -->|"pin_blocked, ..."| security("Security flow"):::step
  handlers -->|no handler yet| person("A person"):::box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

What this step is good for:

- **It decides what the rest of the system sees.** Each handler has its own prompt and tools, made for one kind of
  request. A message sent to the wrong handler starts with the wrong prompt and the wrong tools.
- **It is measured and changed on its own.** It has its own test set and metric, so a new model, new intents or a
  new prompt are checked here before they reach the agent, and the rest of the agent does not change.
- **It is cheap to run on every message.** A small model does it; larger models can be kept for the handlers.
- **The same method fits the other yellow boxes.** Choosing a tool, pulling fields out of a message or checking an
  answer are also steps with an input and an output; each can be improved the same way once it has labelled examples
  and a metric.

The rest of this notebook is about that one step: the problem with writing its prompt by hand, what DSPy changes,
and the three steps from the task to the router in the agent.

## The problem

The router is one call to a language model: it reads a message and chooses its intent. Without a framework, that
call is a prompt template written by hand, plus code that turns the model's reply into something the application
can use:

```python
# the usual way (an illustration, not run here)
PROMPT = """Classify the customer message into exactly one of these intents:
{intents}
Answer with the intent name only.

Message: {message}"""

reply = llm(PROMPT.format(intents=", ".join(INTENTS), message=message))
intent = reply.strip().lower()        # hope the reply is a bare intent name
if intent not in INTENTS:             # it is not: retry, guess or give up
    intent = "unknown"
```

```mermaid
flowchart LR
  A("App code"):::step --> T("Prompt template<br/>written by hand"):::prompt --> L("Model"):::step --> X("Reply text"):::data --> P("Parsing<br/>written by hand"):::step --> R("intent"):::good
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

A pipeline or an agent is the same thing several times: every step has its own template and its own parsing, chained
in code. The template is the only place where the task is described, so the task, the wording, the format of the
answer and the examples all live in one string. That string is then tuned in a loop:

```mermaid
flowchart LR
  W("Write the prompt"):::prompt --> T("Try a few messages"):::data --> J("Judge by eye"):::bad
  J -->|tweak a word| W
  N("New model"):::step -.->|start over| W
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

That is enough for a demo. In an application it has four weak points:

- **Nothing is measured.** "Better" means it looked better on the few messages tried; a fix for one case can break
  others without anyone noticing.
- **It is tied to one model.** Nothing guarantees that wording tuned for one model works as well with the next, so a
  change of model means tuning again.
- **It is glued into the code.** The task, the format and the parsing are mixed in strings and code around them, and
  every step of a pipeline has its own to maintain.
- **The data is not used.** There are usually labelled examples (past messages and the team that handled them), but
  the loop runs on taste.

The DSPy paper [[1]](https://arxiv.org/abs/2310.03714) starts from the same observation: language-model pipelines
are mostly built from hard-coded prompt templates found by trial and error.

## What DSPy is

DSPy [[1]](https://arxiv.org/abs/2310.03714) is an open-source Python framework from Stanford NLP
(code: [github.com/stanfordnlp/dspy](https://github.com/stanfordnlp/dspy), documentation: [dspy.ai](https://dspy.ai/)),
for writing programs that call language models instead of writing their prompts. It keeps the path above, but
changes who writes what.

### What changes

The developer declares the step: its inputs, its outputs and one line saying what it does. This declaration is the
*[signature](https://dspy.ai/current/diving-deeper/signatures-in-depth/)*. DSPy writes the prompt from it and reads the reply back into
typed fields, so there is no template and no parsing code. DSPy also adds something new, before the application
runs: an *[optimizer](https://dspy.ai/current/api/optimizers/)* that uses labelled examples and a metric to write the instruction and
pick the examples that go into the prompt.

```mermaid
flowchart TD
  subgraph runtime["Every call"]
    direction LR
    A("App code"):::step --> M("Module<br/>+ signature"):::step --> AD("Adapter"):::step
    AD <-->|prompt, reply| L("Model"):::step
    AD --> R("pred.label"):::good
  end
  subgraph compile["Once, before: new with DSPy"]
    direction LR
    D("Labelled examples"):::data --> O("Optimizer"):::step
    Me("Metric"):::data --> O
    O --> J("Instruction<br/>+ examples"):::prompt
  end
  compile -->|loaded into the module| runtime
  class runtime,compile box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

| | Hand-written prompt | With DSPy |
|---|---|---|
| The task is described in | a prompt string | a signature: typed fields and a docstring |
| The prompt is written by | the developer | the adapter, from the signature |
| The reply is parsed by | custom code | the adapter, into typed fields |
| Instruction and examples | written and tuned by hand | written by hand, or found by an optimizer from data |
| A new model | the prompt is tuned again | one line changes; the optimizer can run again |
| A pipeline or an agent | templates chained in code | modules called from plain Python |

### One call, step by step

```mermaid
sequenceDiagram
  participant App as App code
  participant P as Predict(Intent)
  participant A as Adapter
  participant LM as Model
  App->>P: classify(text="My PIN is blocked, what do I do?")
  P->>A: signature, instruction, examples, input
  A->>LM: prompt with the fields, the instruction and the examples
  LM-->>A: reply text
  A-->>P: label = "pin_blocked", checked against the 77 names
  P-->>App: Prediction(label="pin_blocked")
```

The prompt itself, exactly as DSPy writes it, is shown in step 1, after the first real call.

### What an optimizer changes, and what it does not

```mermaid
flowchart TD
  subgraph tuned["Changed by an optimizer"]
    direction LR
    I("Instruction"):::prompt ~~~ E("Examples"):::prompt
  end
  subgraph fixed["Unchanged: the code, the signature, the model"]
    direction LR
    M("Message"):::data --> P("dspy.Predict(Intent)"):::step --> L("Model"):::step --> O("label"):::good
  end
  tuned -->|placed in the prompt| fixed
  class tuned,fixed box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

An optimizer changes only the text that goes into the prompt: the instruction and the examples. The application's
code, the signature and the model stay as they are. The model is not trained: its weights, the numbers it learned
during training, do not change. DSPy calls this search *compiling* the program; the result is the same program with
a different instruction and examples inside, saved to a file like a trained model.

### What comes out, and where DSPy is needed

DSPy is needed to write the prompt and to search it. The application does not have to run it: a search produces an
instruction and examples, and the router can use them in two ways (step 3 does both):

```mermaid
flowchart LR
  saved("banking77-intent.json"):::data --> withdspy("Load it with DSPy<br/>in the app"):::step --> model("The model"):::good
  saved --> export("Export the prompt<br/>once"):::prompt --> plain("Send it with<br/>any client"):::step --> model
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

| | With DSPy | As a plain prompt |
|---|---|---|
| The application runs | DSPy and the saved program (3.3), in the app or behind an API ([Deployment](https://dspy.ai/current/tutorials/deployment/)) | its own client for the model's API (3.4) |
| It loads | `banking77-intent.json` | `banking77-intent.prompt.json`: the model, the effort, the system text and the example turns |
| The label is read by | DSPy | a few lines of code |
| After a new search | load the new JSON file | export the prompt again |

### The pieces

| Piece | What it does | In this notebook |
|---|---|---|
| [Signature](https://dspy.ai/current/diving-deeper/signatures-in-depth/) | declares the inputs, the outputs and the task in one line | `Intent`: `text` → `label` |
| [Module](https://dspy.ai/current/diving-deeper/modules/) | calls the model for a signature: [`Predict`](https://dspy.ai/current/api/modules/Predict/) answers directly, [`ChainOfThought`](https://dspy.ai/current/api/modules/ChainOfThought/) reasons first, [`ReAct`](https://dspy.ai/current/api/modules/ReAct/) uses tools | `dspy.Predict(Intent)` |
| [Adapter](https://dspy.ai/current/diving-deeper/adapters/) | writes the messages sent to the model and parses the reply back into fields | the default, `XMLAdapter` |
| [Model](https://dspy.ai/current/getting-started/installation/) | any model behind an API, or a local one | [Claude Haiku 5.5](https://platform.claude.com/docs/en/about-claude/models/overview) |
| [Metric](https://dspy.ai/current/diving-deeper/metrics-and-evaluation/) | a Python function that scores one answer | exact match |
| [Optimizer](https://dspy.ai/current/api/optimizers/) | searches the instruction and the examples against the metric | three of them, in step 2 |

The same pieces build classifiers like this one, extraction of fields from documents, question answering over
documents ([RAG](https://arxiv.org/abs/2005.11401)) and agents that use tools
([ReAct](https://arxiv.org/abs/2210.03629)). A pipeline is plain Python calling several modules, and an optimizer can
tune all of them together [[2]](https://doi.org/10.18653/v1/2024.emnlp-main.525).

## Three steps from a task to an application

Using DSPy in an application takes three steps. The rest of this notebook follows them on one task: sorting the
messages of a bank's customers into 77 intents.

```mermaid
flowchart TD
  subgraph prep["1 · Prepare"]
    direction LR
    a1("Define the step"):::step --> a2("Label examples"):::data --> a3("Split the data"):::data --> a4("Metric and<br/>decision rule"):::step
  end
  subgraph search["2 · Search"]
    direction LR
    b1("Baseline"):::step --> b2("Optimizers"):::step --> b3("Choose by<br/>the rule"):::good
  end
  subgraph ship["3 · Ship"]
    direction LR
    c1("Check on test"):::good --> c2("Count the cost"):::step --> c3("Into the agent"):::step --> c4("Evaluate in place"):::good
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

| Step | What is done | What comes out | In this notebook |
|---|---|---|---|
| 1 · Prepare | define the step, collect and label examples, split them, write the metric and the rule that will choose | a program that runs, four sets of examples, a metric, a decision rule | the `Intent` signature, Banking77 (200 / 300 / 1,000 / 2,580 messages), exact match, a paired test |
| 2 · Search | score the program as it is, run optimizers on train and validation, choose by the rule on the selection set | a better instruction and examples, or the evidence to keep the old prompt | BootstrapRS, MIPROv2 (with and without examples), GEPA |
| 3 · Ship | score the chosen program once on test, count the cost, save it, put it in the agent (with DSPy or as a plain prompt), evaluate it again there | a JSON file, the prompt it sends, the code that uses them, the criteria to watch | 2,580 test messages, the costs, `banking77-intent.json`, `banking77-intent.prompt.json` |

Most of the work is in step 1: a search can only be as good as the examples and the metric it is given.

## Setup

The notebook calls [Claude Haiku 5.5](https://platform.claude.com/docs/en/about-claude/models/overview), Anthropic's
cheapest current model ([prices](https://platform.claude.com/docs/en/about-claude/pricing)), through DSPy. The model
is part of the preparation: the prompt is tuned for the model the search runs with, so the search should run with the
model the application will use. The same holds for its [effort](https://platform.claude.com/docs/en/build-with-claude/effort) level, how much the
model may reason before it answers: `medium` by default on Claude Haiku 5.5. The notebook sets `low`, which the
documentation describes as the most efficient level, for simpler tasks; choosing one of 77 labels is one. The key
comes from a local `.env` file (`ANTHROPIC_API_KEY=...`) or, in
[Colab](https://colab.research.google.com/), from the Secrets panel (the key icon on the left) under the same name.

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

Every call DSPy makes is recorded in the model's `history`, with its tokens and its cost. A small helper adds them up
for one step of the notebook, over every model used (GEPA adds a second one later). DSPy also keeps a cache: a
request it has already sent is answered from disk, for free. Such answers are recorded without tokens, so the helper
counts them apart and leaves them out of the cost.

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

## Step 1 · Prepare

Five things come before any search: the step, labelled examples, separate sets, a metric and the rule that will
choose the winner.

### 1.1 Define the step

Write down what goes in and what comes out. Here a customer message goes in, and one of the 77 intents the bank uses
comes out. If a step cannot be written down like this, it is not ready for a search: the task is still unclear, or it
is several steps that should be split.

The 77 intent names come with the dataset used in 1.2:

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

The signature says the same in code. The docstring is the instruction;
[`Literal`](https://docs.python.org/3/library/typing.html#typing.Literal) lists the 77 allowed answers, so the model
has to pick one of them. [`dspy.Predict`](https://dspy.ai/current/api/modules/Predict/) turns the signature into a call to the model.
There is no prompt text anywhere. One call, on the message from the diagram above:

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

This is the prompt DSPy wrote from the signature, and the model's reply, as
[`dspy.inspect_history`](https://dspy.ai/current/api/utils/inspect_history/) prints them. Worth reading once: the instruction is the
docstring of `Intent` and the 77 intents are listed in the output field. The searches in step 2 change the
instruction, the examples, or both.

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

### 1.2 Collect labelled examples

A search learns from examples: inputs together with the answer a person would accept. They should look like the real
traffic, taken from logs or tickets and labelled by people. The DSPy guide notes that 30 examples already help and
recommends at least 300
[[6]](https://github.com/stanfordnlp/dspy/blob/0ccdb1415caefc9a0d10adf98cd4a2d74387ce4a/docs/docs/learn/optimization/overview.md);
covering the hard cases matters more than the count.

Here they come ready-made. Banking77 [[3]](https://doi.org/10.18653/v1/2020.nlp4convai-1.5) is a public dataset of
messages from customers of a bank ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)), each labelled with the
intent behind it. It is a good test for prompts: many of the 77 intents are close to each other, and a wrong answer is
easy to count. It was loaded above, from the [Hugging Face Hub](https://huggingface.co/datasets/PolyAI/banking77)
with the [`datasets`](https://huggingface.co/docs/datasets) library:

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

Two official splits, *train* and *test*. Each row has only two fields: `text`, the message as the customer wrote
it, and `label`, the number of its intent; `LABELS` turns the number into a name.

The hard part is that many intents are close. Two training messages from each of five intents about cards and
exchange rates:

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

How many training messages each intent has, and how long the messages are:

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

![Output of cell 22](/images/posts/dspy-prompt-search/cell-22-1.svg)

</div>

<div class="nb-output" markdown="1">

```text
messages per intent: 35 to 187 · words per message: median 10, longest 79
```

</div>

**Building your own set.** Without a public dataset, the examples are a file the team writes: one line per example,
with the input and the answer. A few rules make it worth searching on:

- Take the inputs from real traffic (logs, tickets, emails), not invented ones, and remove personal data first.
- Write a short labelling guide: one line per intent saying what belongs there, with a borderline case or two. Two
  people labelling the same message should pick the same intent; when they often do not, the intents (or the step)
  need work before any search.
- Keep the hard cases: close intents, short or vague messages, the mistakes the current system makes.

This is what such a file looks like, in the [JSON Lines](https://jsonlines.org/) format, written here from one training
message of each of three intents, and how it becomes DSPy examples:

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

Each line becomes a [`dspy.Example`](https://dspy.ai/current/deep-dive/data-handling/examples/); `with_inputs("text")` marks the
message as the input, so DSPy knows that `label` is the answer to predict. A spreadsheet or a CSV file works the same
way: two columns, `text` and `label`.

### 1.3 Split the data

The examples are used in four ways, and keeping them apart is what makes the final number honest:

```mermaid
flowchart LR
  subgraph loop["Used again and again during a search"]
    direction LR
    TR("Train · 200<br/>examples, feedback"):::data --> C("Candidate<br/>prompts"):::prompt --> V("Validation · 300<br/>run and score"):::step
    V -->|next candidate| C
  end
  loop -->|each search's best| S("Selection · 1,000<br/>choose by the rule"):::step -->|the choice| T("Test · 2,580<br/>scored once"):::good
  class loop box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

*Train* supplies the examples and the feedback, *validation* scores the candidates inside each search, *selection*
chooses between the searches and the starting program, and *test* gives the final number and never chooses
anything. If a program is changed because of its mistakes on test, the test set has become search data too.

**Why selection is a set of its own.** Each search returns the candidate with the best of many validation scores,
and the best of many noisy scores is likely to be high partly by luck. Comparing the searches on the messages they
were tuned on favours the luckiest one; the selection set is used by no search. It is also larger, because the
noise in an accuracy shrinks with the number of messages: near 75%, its standard error is about 2.5 points on 300
messages and 1.4 points on 1,000. Validation stays at 300 because the searches set their budget around it: with
`auto="medium"`, MIPROv2 scores at most 300 validation messages, however many it is given
([its settings](https://github.com/stanfordnlp/dspy/blob/4e9db7a83e71e4c36315a2402ae7ffd0c6493404/dspy/teleprompt/mipro_optimizer_v2.py#L46-L50)),
and GEPA's budget grows with the size of the set.

Train, validation and selection are drawn from the official training split, test from the official test split. An
earlier version of this notebook chose on the 300 validation messages and scored on 500 test messages; the setup
here was changed because of what those 500 showed. They have influenced a decision, so they are left out, and the
test set is the other 2,580:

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

### 1.4 Write the metric

The metric decides what every search in step 2 optimizes. Here it is exact match: an answer scores 1 when the
predicted intent is the labelled one, and 0 otherwise.

```mermaid
flowchart LR
  Q("“I still have not received<br/>my new card”"):::data --> A1("card_arrival"):::good --> Y("1 · accept"):::good
  Q --> A2("card_delivery_estimate"):::bad --> N("0 · reject"):::bad
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

For free text the metric is harder to write: a rule, a comparison with a reference answer, or a second model acting
as judge [[9]](https://arxiv.org/abs/2306.05685), which costs calls and needs checking itself. Whatever it is, the
search optimizes exactly what it measures, loopholes included. Search 3 needs a metric that also says, in a sentence,
what went wrong; it is written there.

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

### 1.5 Decide how the winner will be chosen

The rule that picks the program for the application is written now, before any search, so that no result can bend
it. A search is worth shipping only if it beats the starting program clearly, not by a few lucky messages:

- Every program is compared with the baseline on the same 1,000 selection messages: how many it fixes and how many it
  breaks.
- [McNemar's test](https://en.wikipedia.org/wiki/McNemar%27s_test) [[12]](https://doi.org/10.1007/BF02295996) gives
  the chance of a split of fixed and broken messages at least that uneven if the two programs were equally good. It is
  the test recommended for comparing two learning methods that can be run only once
  [[13]](https://doi.org/10.1162/089976698300017197), as a paid search is here.
- A program qualifies if it fixes more than it breaks and that chance is below 5% divided by the number of programs
  compared with the baseline (the [Bonferroni correction](https://en.wikipedia.org/wiki/Bonferroni_correction)): the
  more programs are compared, the more likely one of them wins by luck.
- Among the programs that qualify, the one with the best selection accuracy is chosen. If none qualifies, the
  baseline stays.

Accuracies on test come with a 95% interval, the
[Wilson score interval](https://en.wikipedia.org/wiki/Binomial_proportion_confidence_interval#Wilson_score_interval)
[[14]](https://doi.org/10.1080/01621459.1927.10502953): the range the accuracy on all such messages is likely to be
in. In code, with a few made-up splits of 1,000 messages to show where the line falls:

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

## Step 2 · Search

A search runs the program many times on train and validation and keeps what scores best. Every run is a call to the
model, so a search needs a budget; the cost of every step is counted in step 3. First the starting point, then how a
search uses its runs, then three optimizers and the choice between them.

### 2.1 The starting point

The baseline is the program from step 1 as it is: the one-line instruction and no examples.
[`dspy.Evaluate`](https://dspy.ai/current/api/evaluation/Evaluate/) runs a program on a set of messages in parallel and reports the
average, here the accuracy in percent on the 300 validation messages. Every search is measured against this number.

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

### 2.2 How a search turns runs into a better prompt

Every optimizer does the same thing at heart: it runs candidate prompts on labelled examples and uses what it sees
to decide what to try or keep next. What differs is *what* it takes from those runs
[[8]](https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts). A score says which candidate did better; a
diagnosis says what to repair:

```mermaid
flowchart LR
  R("“the card payment<br/>exchange rate is wrong”<br/>answer: exchange_rate"):::data
  R --> S("Score: 0"):::bad -->|ranks this prompt| C("Compare<br/>candidates"):::prompt
  R --> D("Diagnosis: a complaint<br/>about a card payment"):::bad -->|suggests an edit| E("Rule for the<br/>instruction"):::prompt
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

(The message is from the test set; the wrong answer is made up to show the idea. The right intent is
`card_payment_wrong_exchange_rate`.)

The three optimizers below differ along that one question: how does the evidence from running the program shape the
next candidate?

```mermaid
flowchart LR
  E1("Successful runs"):::data --> O1("BootstrapRS"):::step --> R1("Examples"):::good
  E2("Scores of<br/>combinations"):::data --> O2("MIPROv2"):::step --> R2("Instruction<br/>+ examples"):::good
  E3("Runs + feedback"):::data --> O3("GEPA"):::step --> R3("New instruction<br/>text"):::good
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

- **[BootstrapFewShotWithRandomSearch](https://dspy.ai/current/api/optimizers/BootstrapFewShotWithRandomSearch/)** turns successful
  runs into examples, tries several sets of them and keeps the one that scores best.
- **[MIPROv2](https://dspy.ai/current/api/optimizers/MIPROv2/)** writes candidate instructions from what it knows about the data and the
  program, then uses scores to search pairs of an instruction and a set of examples.
- **[GEPA](https://dspy.ai/current/api/optimizers/GEPA/overview/)** reads failed runs together with feedback on why they failed and
  writes new instructions from them. It can keep a candidate that is best on a few messages, even when its average
  is lower.

They change different parts of the prompt, so they are different strategies rather than better and worse versions
of one.

### 2.3 Search 1: turn successful runs into examples

A labelled message says what the right intent is; it does not show the model a worked run.
*[Bootstrapping](https://dspy.ai/current/diving-deeper/bootstrap-fewshot-family/)* fills that in: run the program on training messages
and keep the runs the metric accepts, as examples (DSPy calls them demonstrations).

```mermaid
flowchart LR
  M("Training message"):::data --> R("Run the program"):::step --> Q{"Correct?"}
  Q -->|yes| D("Example:<br/>message → label"):::good
  Q -->|no| X("Dropped"):::bad
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

For one step, a kept run looks like a labelled message. In a pipeline it gives more: examples for the intermediate
steps too, which the labels alone do not have. A kept run is only as good as the metric that accepted it.

[`BootstrapFewShotWithRandomSearch`](https://dspy.ai/current/api/optimizers/BootstrapFewShotWithRandomSearch/) (BootstrapRS for short)
builds several candidate programs this way and keeps the one with the best validation score:

```mermaid
flowchart LR
  T("Train"):::data --> Z("No examples"):::prompt
  T --> L("Labelled<br/>messages only"):::prompt
  T --> B("Bootstrapped,<br/>in order"):::prompt
  T --> S("Bootstrapped,<br/>shuffled × 6"):::prompt
  Z & L & B & S --> V("Score each on<br/>validation"):::step --> K("Keep the best"):::good
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

The instruction stays the same. The scores decide which candidate is kept; they do not guide how the next one is
built, since each shuffle is random.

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

### 2.4 Search 2: search instructions and examples together

[MIPROv2](https://dspy.ai/current/api/optimizers/MIPROv2/) [[2]](https://doi.org/10.18653/v1/2024.emnlp-main.525) also changes the
instruction. It works in three stages [[5]](https://dspy.ai/current/api/optimizers/MIPROv2/): bootstrap several example sets (as in
Search 1), propose several instructions, then search for the best pair.

**Proposing instructions.** A model writes candidate instructions from what it is shown about the task:

```mermaid
flowchart LR
  D("Summary of<br/>the data"):::data --> P("Proposal<br/>model"):::step
  G("The program"):::data --> P
  E("Bootstrapped<br/>examples"):::data --> P
  T("A style tip"):::data --> P
  P --> I("Instruction pool<br/>fixed before the search"):::prompt
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

The tip is drawn at random from a short list ("keep the instruction clear and concise", "include a persona", ...),
so the pool is varied. The original instruction stays in the pool. Grounding the proposals in the data helps; it does
not guarantee that every proposed rule is right.

**Searching pairs.** A candidate program is one instruction and one example set, taken from the two pools:

```mermaid
flowchart LR
  subgraph pools["The two pools"]
    direction TB
    IP("Instructions<br/>I1 · I2 · … · In"):::prompt
    DP("Example sets<br/>D1 · D2 · … · Dn"):::prompt
  end
  pools -->|pick one of each| C("Candidate<br/>I2 + D5"):::step --> S("Score"):::good
  class pools box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

With *n* instructions and *n* example sets there are *n*² pairs, too many to score them all on 300 messages. A
[Bayesian optimization](https://en.wikipedia.org/wiki/Bayesian_optimization) method chooses the next pair to try.
MIPROv2 uses [Optuna](https://optuna.org/)'s
[TPE](https://optuna.readthedocs.io/en/stable/reference/samplers/generated/optuna.samplers.TPESampler.html) sampler
(Tree-structured Parzen Estimator
[[10]](https://papers.nips.cc/paper_files/paper/2011/hash/86e8f7ab32cfd12577bc2619bc635690-Abstract.html)): it splits
the pairs tried so far into the better-scoring ones and the rest, and favours new pairs that look like the first group
and not like the second:

$$a(x) = \frac{l(x)}{g(x)}$$

where $$l(x)$$ is how likely the pair $$x$$ is among the good pairs and $$g(x)$$ among the rest.

```mermaid
flowchart LR
  H("Pairs tried<br/>+ scores"):::data --> G("Good group"):::good
  H --> B("The rest"):::bad
  G & B --> F("Favour high<br/>l(x) / g(x)"):::prompt --> N("Next pair"):::step
  N -->|score| H
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

The scores steer which existing pieces are tried next. They do not write new text: an instruction missing from the
pool cannot be found by searching longer.

**Cheap trials, then a full check.** Each trial scores its pair on a batch of 35 validation messages. Every few
trials, the best pair so far is scored on all 300, and only a better full score replaces the program returned. Two
pairs can swap places between a small batch and the full set, which is why the full check exists. `auto="medium"`
sets the number of candidates and trials; the proposal model is the same Claude Haiku 5.5.

DSPy's logging is turned off here: the search would print a line for every trial. The chart below shows the same trials.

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

`optimized.trial_logs` keeps every trial. Blue dots are single pairs scored on a batch of 35 messages: noisy, since
one message is almost 3 points. Orange points are the full evaluations on all 300 validation messages; the first one
is the program before any optimization.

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

![Output of cell 40](/images/posts/dspy-prompt-search/cell-40-1.svg)

</div>

The instructions that reached a full evaluation, with their validation score:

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

**The same search, without examples.** The examples a search adds cover at most 4 of the 77 intents, and they make
every call longer. With `max_bootstrapped_demos=0` and `max_labeled_demos=0`, MIPROv2 searches the instruction alone,
with the same number of trials; it still shows the proposal model a few bootstrapped runs, to ground the instructions
it writes, and then drops them. The selection set will show whether the examples help here:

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

### 2.5 Search 3: learn from failures

A score tells the search that a candidate lost, not how to repair it. [GEPA](https://dspy.ai/current/api/optimizers/GEPA/overview/)
[[4]](https://arxiv.org/abs/2507.19457) reads the failed runs themselves. For each one, a *reflection* model gets
what the program saw, what it answered, feedback on what went wrong and the current instruction, and writes a new
instruction:

```mermaid
flowchart LR
  subgraph rec["What the reflection model reads"]
    direction TB
    I("Message"):::data
    O("Answer given"):::bad
    F("Feedback"):::bad
    C("Current instruction"):::prompt
  end
  rec --> R("Reflection<br/>model"):::step --> N("New instruction"):::prompt --> E("Must pass<br/>evaluation"):::good
  class rec box
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

The feedback comes from the metric, so the metric has to return text as well as a score. The one used here says which
intent was expected; a richer one could also say what separates the two intents. A vague feedback ("wrong") leaves the
reflection model to guess the cause, and a wrong diagnosis can push the search toward a worse instruction.

**Each edit has to earn its place.** GEPA runs a parent program on a small batch of training messages, reflects,
writes a child and runs the child on the same batch. Only a child that scores higher on that batch is scored on the
validation set and kept:

```mermaid
flowchart LR
  P("Parent"):::prompt --> B("Run on a<br/>train batch"):::step --> R("Reflect,<br/>edit"):::step --> C("Child"):::prompt
  C --> G{"Better on the<br/>same batch?"}
  G -->|yes| V("Score on validation,<br/>keep"):::good
  G -->|no| X("Dropped"):::bad
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

**It keeps specialists.** The next parent is not always the candidate with the best average. GEPA keeps every
candidate that is the best on at least one validation message (the paper calls this set the
[Pareto frontier](https://en.wikipedia.org/wiki/Pareto_front)), and picks parents among them, more often the ones
that are best on more messages. A candidate that is the only one to solve a few hard messages stays in play. The
program returned at the end is still the one with the best average.

GEPA edits only the instruction here and leaves the examples as they are (none, for this program). Its reflection
model should be a strong one, so this notebook uses
[Claude Sonnet 5.5](https://platform.claude.com/docs/en/about-claude/models/overview) for reflection and keeps Haiku
5.5 for the program.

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

Every candidate GEPA kept, the one it came from, its validation score and on how many validation messages it is the
best (ties included):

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

### 2.6 Choose on the selection set

The three optimizers take different evidence from the runs and change different parts of the prompt:

| | Uses | Changes | Fits when |
|---|---|---|---|
| BootstrapRS | successful runs | the examples | the model needs to see the format or the style |
| MIPROv2 | scores of instruction + example pairs | both, from fixed pools | both matter and there is budget for many trials |
| GEPA | failed runs + feedback | the instruction text | failures can be explained in words |

The DSPy guides
[[7]](https://github.com/stanfordnlp/dspy/blob/c85fae85e5dbf504d7fe46042cd88b93e3787023/docs/docs/learn/optimization/optimizers.md)
add rules of thumb: [BootstrapFewShot](https://dspy.ai/current/api/optimizers/BootstrapFewShot/) with about 10 examples, the
random-search variant with 50 or more, MIPROv2 with 200 or more and a budget for 40 trials or more. Examples tuned on
a small train set tend to overfit, while a rewritten instruction tends to transfer better. When the model itself is
the limit, [BootstrapFinetune](https://dspy.ai/current/api/optimizers/BootstrapFinetune/) fine-tunes a smaller model on the good runs
of the program instead.

Each search returns its candidate with the best validation score. The choice between them, and against the
baseline, is made by the rule from 1.5 on the 1,000 selection messages, which no search has used. Test stays
untouched. First every program runs on the selection set. These runs, and those on test, use a copy of the model
without DSPy's cache: a search can return a program identical to another one, and each should still be measured on
its own calls. A reply that is not one of the 77 labels counts as a wrong answer, and the code prints how many there
were.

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

Then the rule: each program against the baseline, with the messages it fixed and broke and McNemar's *p*:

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

## Step 3 · Ship

The chosen program is now frozen: its instruction, its examples, the model and the metric. What remains is to check
it once on test, count what it costs, put it in the application and evaluate it again there.

### 3.1 Check on test

The 2,580 test messages were used by no search and by no choice. In an application only the chosen program is scored
on test; here all five are, to compare the methods (the choice is already made). For each: the accuracy with its 95%
interval and, against the baseline, the messages it fixed and broke, with McNemar's *p*:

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

The three sets side by side. They are different samples, so every program scores differently on each; what
matters is whether the order on selection, which made the choice, holds on test:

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

![Output of cell 57](/images/posts/dspy-prompt-search/cell-57-1.svg)

</div>

A few of the test messages the chosen program fixed. If the baseline was kept, the search with the best test score
is shown instead, only to see what a search changes:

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

### 3.2 Count the cost

There are two costs. The search runs once, offline; the application only loads its result:

```mermaid
flowchart TD
  subgraph compile["Compile · once"]
    direction LR
    C1("Candidates"):::prompt --> L1("Search loop"):::step
  end
  compile --> J("Saved program<br/>instruction + examples"):::good
  subgraph serve["Serve · every request"]
    direction LR
    M("Message"):::data --> P("Program"):::step --> A("Intent"):::good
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

What each step cost here, in calls to the models, tokens and dollars:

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

The search is paid once. The prompt is paid on every message, and the examples a search adds make it longer. Per
test message, for each program:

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

Over $$N$$ requests:

$$C_\text{total} = C_\text{search} + N \cdot c_\text{request}$$

A search that costs more can pay off if it finds a program that is better or cheaper per request; a longer prompt
costs more on every request [[8]](https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts).

### 3.3 Save it and load it in the application

The result of a search is data, not code: the instruction and the examples, saved as JSON
([Saving and loading](https://dspy.ai/current/diving-deeper/saving-and-loading/) in the DSPy docs). Loading them into a fresh
`dspy.Predict(Intent)` gives back the chosen program, without searching again.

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

In an application, that is all the code there is:

```python
import dspy
from intents import Intent              # the same signature as in this notebook

dspy.configure(lm=dspy.LM("anthropic/claude-haiku-5-5", reasoning_effort="low"))   # as in the search
classify = dspy.Predict(Intent)
classify.load("banking77-intent.json")   # the instruction and examples found by the search

def route(message: str) -> str:
    return classify(text=message).label
```

Run the search again when the model, the intents or the metric change, or when the messages drift away from the
examples. The new program then goes through steps 2 and 3 again, and is checked on fresh test messages.

### 3.4 Use it without DSPy

This is the second way from *What comes out, and where DSPy is needed*. What DSPy sends to the model is ordinary chat messages: a system text with the instruction, the 77 allowed labels and
the reply format; each example as a user turn and an assistant turn; then the new message. The
[adapter](https://dspy.ai/current/diving-deeper/adapters/) writes them; with none configured, DSPy 3.5 uses
[`XMLAdapter`](https://dspy.ai/current/api/adapters/XMLAdapter/), which asks for the answer between `<label>` tags. Rendered once from
the saved program, with a placeholder where the message goes, they become a prompt any framework can send. The check
at the end compares it with the messages DSPy itself sends for a new message:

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

The application side does not import DSPy. It reads the file, puts the message in place of the placeholder, sends
the messages with the provider's own client (here [Anthropic's Python SDK](https://github.com/anthropics/anthropic-sdk-python);
any chat API takes the same system text and turns) and reads the label between the tags:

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

### 3.5 Evaluate it where it runs

The program is checked again wherever it is put, at three levels. The first fits in this notebook; the other two need
the team's own conversations and logs.

```mermaid
flowchart LR
  alone("1 · The step alone<br/>test messages"):::step --> whole("2 · The whole agent<br/>test conversations"):::step --> live("3 · In production<br/>a labelled sample"):::step
  live -.->|drift, new intents| again("Steps 1 to 3 again"):::prompt
  classDef data fill:#c9eef5,stroke:#333,color:#111
  classDef prompt fill:#fdf0a8,stroke:#333,color:#111
  classDef step fill:#fdd8b0,stroke:#333,color:#111
  classDef good fill:#d8f1c6,stroke:#333,color:#111
  classDef bad fill:#f9d2e0,stroke:#333,color:#111
  classDef box fill:#ffffff,stroke:#888,stroke-dasharray:4 3
```

What to measure at each level:

| Level | Criterion | What it shows | Where |
|---|---|---|---|
| Step | Accuracy | share of test messages with the right label | 3.1 with DSPy, below without |
| Step | Valid answers | share of replies that name one of the 77 intents; the code needs a fallback for the rest | below |
| Step | Agreement with DSPy | share of test messages where the plain prompt gives DSPy's label; checks the export | below |
| Step | Confused intents | the pairs of intents mixed up most: missing examples, or two intents that overlap | below |
| Step | Cost per message | input and output tokens, times the price | 3.2, below |
| Step | Latency | seconds per call: the median and the slowest 5% | below |
| Agent | Right handler | share of test conversations that reach the handler that owns them | the team's test conversations |
| Agent | Task solved | share of conversations closed correctly, as the team defines it | the same |
| Agent | Handoffs | share of conversations passed to a person | the same |
| Agent | Cost and time per conversation | every call in the conversation, not only the router | the same |
| Production | Accuracy on a sample | people label a sample of live messages, for example each week; a clear drop below the test score means the messages have drifted | the logs |
| Production | New kinds of request | live messages people label as none of the 77 intents; when they grow, add an intent and run steps 1 to 3 again | the logs |

The step level, without DSPy, on the same 2,580 test messages (16 calls at a time, as `dspy.Evaluate` made them in
3.1):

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

The intents the plain prompt confuses most:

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

Both columns send the same messages to the same model (checked in 3.4), so a large gap between them would point to a
mistake in the export or in reading the reply. The agent and production levels use the other rows of the table, on
the team's own conversations and logs.

## Takeaways

- **The rule matters more than the optimizer.** On the 300 validation messages, BootstrapRS and MIPROv2 both reached
  77.0% against the baseline's 73.3%. On the 1,000 selection messages no search fixed clearly more than it broke:
  BootstrapRS fell to 72.5% (42 fixed, 63 broken), MIPROv2 reached 75.3% against 74.6% (*p* = 0.55). The best of
  many trials on a small set is an optimistic score; a set no search has used says whether the gain is real.
- **The baseline stayed, and test agrees.** On the 2,580 test messages the baseline scored 76.6% (74.9 to 78.2%), and
  BootstrapRS, MIPROv2 and MIPROv2 without examples were within 0.3 points of it. GEPA scored 78.0% (123 fixed, 88
  broken, *p* = 0.019): a hint, not seen on selection (75.5% against 74.6%, *p* = 0.42). Choosing GEPA now would
  make test the set that chooses; the next step is a new search or new data, judged by the same rule.
- **A better prompt can cost more.** GEPA's long instruction raises the input from 2,640 to 4,467 tokens per message:
  \$0.46 instead of \$0.28 per 1,000 messages. MIPROv2's examples add a fifth.
- **The result does not need DSPy.** Exported as a plain prompt and sent with the Anthropic client, the baseline
  scored 76.05% on test against 76.59% through DSPy, gave the same label for 96.4% of the messages and answered in
  0.53 s (median).
- **Finding out is cheap.** The four searches and the scoring of five programs on 300 + 1,000 + 2,580 messages cost
  \$8.45 with Haiku 5.5; the searches were \$2.50 of it. The selection and test sets and the rule stay, so the
  search can run again when the model, the intents or the messages change.

## References

1. Khattab O., Singhvi A., Maheshwari P., et al. DSPy: Compiling Declarative Language Model Calls into
   Self-Improving Pipelines. arXiv:2310.03714, 2023. [https://arxiv.org/abs/2310.03714](https://arxiv.org/abs/2310.03714)
2. Opsahl-Ong K., Ryan M. J., Purtell J., Broman D., Potts C., Zaharia M., Khattab O. Optimizing Instructions and
   Demonstrations for Multi-Stage Language Model Programs. EMNLP 2024.
   [https://doi.org/10.18653/v1/2024.emnlp-main.525](https://doi.org/10.18653/v1/2024.emnlp-main.525)
3. Casanueva I., Temčinas T., Gerz D., Henderson M., Vulić I. Efficient Intent Detection with Dual Sentence
   Encoders. NLP4ConvAI 2020. [https://doi.org/10.18653/v1/2020.nlp4convai-1.5](https://doi.org/10.18653/v1/2020.nlp4convai-1.5)
4. Agrawal L. A., Tan S., Soylu D., et al. GEPA: Reflective Prompt Evolution Can Outperform Reinforcement Learning.
   arXiv:2507.19457, 2025. [https://arxiv.org/abs/2507.19457](https://arxiv.org/abs/2507.19457)
5. DSPy documentation: MIPROv2. [https://dspy.ai/current/api/optimizers/MIPROv2/](https://dspy.ai/current/api/optimizers/MIPROv2/)
6. DSPy documentation: Optimization in DSPy. The page is no longer on dspy.ai; its source in the DSPy repository:
   [github.com/stanfordnlp/dspy/…/learn/optimization/overview.md](https://github.com/stanfordnlp/dspy/blob/0ccdb1415caefc9a0d10adf98cd4a2d74387ce4a/docs/docs/learn/optimization/overview.md)
7. DSPy documentation: Optimizers (source in the DSPy repository:
   [github.com/stanfordnlp/dspy/…/learn/optimization/optimizers.md](https://github.com/stanfordnlp/dspy/blob/c85fae85e5dbf504d7fe46042cd88b93e3787023/docs/docs/learn/optimization/optimizers.md))
   and Choosing an optimizer ([https://dspy.ai/current/diving-deeper/choosing-an-optimizer/](https://dspy.ai/current/diving-deeper/choosing-an-optimizer/)).
8. Benveniste D. How DSPy Searches for Better Prompts. The AiEdge Newsletter, 30 November 2026.
   [https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts](https://www.theaiedge.io/p/how-dspy-searches-for-better-prompts)
   The way the searches are compared here (2.2 to 2.5) and the style of the diagrams follow this article.
9. Zheng L., Chiang W.-L., Sheng Y., et al. Judging LLM-as-a-Judge with MT-Bench and Chatbot Arena. NeurIPS 2023.
   [https://arxiv.org/abs/2306.05685](https://arxiv.org/abs/2306.05685)
10. Bergstra J., Bardenet R., Bengio Y., Kégl B. Algorithms for Hyper-Parameter Optimization. NeurIPS 2011.
   [https://papers.nips.cc/paper_files/paper/2011/hash/86e8f7ab32cfd12577bc2619bc635690-Abstract.html](https://papers.nips.cc/paper_files/paper/2011/hash/86e8f7ab32cfd12577bc2619bc635690-Abstract.html)
11. Erik S., Zhang B. Building effective agents. Anthropic, 19 December 2024.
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
