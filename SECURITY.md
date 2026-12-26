# Sicurezza

## Cosa fa ClaudeProfile.ps1, e cosa no

| | |
|---|---|
| **Rete** | Nessuna. Lo script e l'avviatore non contattano nessun server. |
| **Privilegi** | Gira con il tuo utente, senza diritti di amministratore. |
| **Credenziali** | Non legge né copia accessi o token. Ogni profilo fa il proprio accesso. Con `-GitHubUser` controlla solo che nel Gestore credenziali di Windows esista una voce `gh:github.com:<utente>`: legge il **nome** della voce con `cmdkey /list`, mai il contenuto. Il file `gh\hosts.yml` del profilo non contiene token. |
| **Registro di Windows** | Non lo modifica. |
| **Scritture** | Solo nella cartella dei profili (predefinita `%USERPROFILE%\ClaudeProfili`) e nei collegamenti `Claude (<nome>).lnk` su Desktop, menu Start ed Esecuzione automatica. |
| **Cancellazioni** | Solo i collegamenti elencati nel `profilo.json` del profilo. La cartella dati solo con `remove -DeleteData`, solo se contiene `profilo.json` creato da questo strumento, solo se è dentro la cartella dei profili e solo dopo aver scritto il nome del profilo per conferma. |
| **Profilo aperto** | `remove` rifiuta di agire su un profilo in esecuzione. |
| **App di Claude** | Non viene modificata. Lo script avvia l'app installata con l'opzione `--user-data-dir`. |

## Cosa fa SmistatoreLink.ps1 (facoltativo)

| | |
|---|---|
| **Rete** | Nessuna. |
| **Privilegi** | Gira con il tuo utente, senza diritti di amministratore. |
| **Registro di Windows** | Solo `HKCU`: `Software\Classes\ClaudeSmistatore.Link`, `Software\ClaudeSmistatore` e il valore `ClaudeSmistatore` in `Software\RegisteredApplications`. Non forza l'app predefinita: la scegli tu nelle Impostazioni. |
| **File** | Solo `%LOCALAPPDATA%\ClaudeSmistatore`: `smista.vbs`, `smista.ps1` e `registro.txt`. |
| **Link ricevuti** | Vanno trattati come non affidabili, perché possono arrivare da qualsiasi pagina web, e come segreti, perché possono contenere codici di accesso. `smista.vbs` accetta solo `claude:` seguito dai caratteri ammessi in un URL (niente spazi, virgolette o barre rovesciate) e passa il link in una variabile d'ambiente, non nella riga di comando di PowerShell. `registro.txt` contiene solo data e istanza. |
| **Criteri di PowerShell** | Non vengono modificati. `smista.vbs` avvia `smista.ps1` con `-ExecutionPolicy Bypass` valido solo per quel processo. |
| **Rimozione** | La scelta `3` cancella le voci di registro e i file elencati qui sopra. |

Il link va all'istanza usata per ultima, **qualunque** sia. Un link di accesso aperto dopo essere passati a un'altra finestra di Claude arriva a quella.

## Input e quoting

- I nomi dei profili sono limitati a `[a-z0-9-]`, al massimo 40 caratteri, senza nomi riservati di Windows (`con`, `nul`, `com1`…) né il prefisso `claude-`. Nessun nome può uscire dalla cartella dei profili.
- L'avviatore VBScript ricontrolla il nome con la stessa regola prima di usarlo e avvia Claude solo dai due percorsi noti:
  - `%LOCALAPPDATA%\Microsoft\WindowsApps\claude-desktop.exe` (alias del Microsoft Store);
  - `%LOCALAPPDATA%\AnthropicClaude\claude.exe` (installazione classica).

## Isolamento: cosa aspettarsi

I profili sono separati per **cartelle**, non da un sandbox. Qualsiasi programma che gira con il tuo utente può leggere le cartelle di tutti i profili, come può già leggere quella del Claude principale.

Rischi noti, descritti nel README:
- i link `claude://` vengono consegnati al Claude principale o, con lo smistatore, all'istanza usata per ultima;
- Claude in Chrome e Cowork usano componenti condivisi tra le istanze.

## Segnalare un problema

Per un problema di sicurezza (per esempio un profilo che vede i dati di un altro, o lo script che scrive fuori dai percorsi indicati) usa **Security → Report a vulnerability** su GitHub invece di aprire una issue pubblica.

Le vulnerabilità di Claude Desktop vanno segnalate ad Anthropic: https://www.anthropic.com/responsible-disclosure-policy
