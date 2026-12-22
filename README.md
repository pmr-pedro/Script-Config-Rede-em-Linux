# config_rede.sh — Automação da Configuração de Rede em Linux

Script em **Bash** que automatiza a configuração de uma interface de rede numa máquina Linux. Pede e valida os dados de rede, aplica a configuração, testa a conectividade e guarda um registo de tudo num ficheiro de log.


---

## Funcionalidades

- Verifica se o script está a ser executado com privilégios de administrador (root)
- Lista as interfaces de rede disponíveis e valida a interface escolhida
- Pede e valida o endereço IPv4, o prefixo, o gateway e dois servidores DNS
- Calcula a máscara, o endereço de rede e o endereço de broadcast
- Mostra um resumo e pede confirmação antes de aplicar as alterações
- Ativa a interface e configura o IP, o gateway por omissão e os servidores DNS
- Testa a conectividade: interface ativa, IP atribuído, ping ao gateway, ping a um endereço externo e resolução DNS
- Opcionalmente, torna a configuração permanente, gravando-a no NetworkManager
- Mostra mensagens de sucesso e de erro em cada passo, com cores
- Guarda o registo da execução, com data e hora, em `config_rede.log`
- Termina com código `0` (sucesso) ou `1` (algum teste falhou)

**Requisitos:** Linux com bash, `iproute2`, `resolvectl` (systemd-resolved) e, para a opção permanente, `nmcli` (NetworkManager). Testado em Ubuntu.

## Utilização

```bash
chmod +x config_rede.sh
sudo ./config_rede.sh
```

O script faz as perguntas uma a uma. Exemplo de valores:

| Parâmetro | Exemplo |
| --- | --- |
| Interface | `ens37` |
| Endereço IP | `192.168.92.150` |
| Prefixo | `24` |
| Gateway | `192.168.92.2` |
| DNS primário | `1.1.1.1` |
| DNS secundário | `8.8.8.8` |

Antes de configurar, verifica os dados atuais da tua rede com `ip -br addr` e `ip route`.

O ficheiro de log fica definido na variável `LOG`, no topo do script.

## Validações

| Campo | Verificações |
| --- | --- |
| Interface | não vazia; existe em `/sys/class/net`; não é a loopback (`lo`) |
| Endereço IP | formato IPv4 válido (0–255, sem zeros à esquerda); não pertence a gamas reservadas; não está atribuído a outra interface da máquina; não está em uso na rede (teste por ping) |
| Prefixo | número inteiro entre 8 e 30 |
| IP + prefixo | o IP não é o endereço de rede nem o de broadcast |
| Gateway | IPv4 válido e não reservado; diferente do IP; pertence à mesma rede do IP; não é o endereço de rede nem o de broadcast |
| DNS | IPv4 válido e não reservado; o secundário é diferente do primário |
| Confirmação | só aceita S ou N; com N, volta ao início das perguntas |

Gamas reservadas recusadas: `0.0.0.0/8`, `127.0.0.0/8` (loopback), `169.254.0.0/16` (link-local), `224.0.0.0/4` (multicast) e `240.0.0.0/4` (reservado/broadcast).

## Funcionamento

1. Verificação de privilégios de root
2. Escolha e validação da interface
3. Pedido e validação do IP, prefixo, gateway e DNS
4. Resumo das definições e confirmação (S/N)
5. Aplicação da configuração:
   - `ip link set <interface> up`
   - `ip addr flush dev <interface>`
   - `ip addr add <ip>/<prefixo> dev <interface>`
   - `ip route replace default via <gateway> dev <interface>`
   - `resolvectl dns <interface> <dns1> <dns2>`
6. Testes de conectividade
7. Configuração permanente (opcional), com `nmcli connection add` e `nmcli connection up`
8. Resumo final e registo no log

## Exemplo de log

```
[ 2026-12-21 22:24:47 ]  -->> OK! IP 192.168.92.150/24 atribuído com sucesso!
[ 2026-12-21 22:24:47 ]  -->> OK! Gateway 192.168.92.2 configurado com sucesso!
[ 2026-12-21 22:24:49 ]  -->> OK! Gateway 192.168.92.2 responde ao ping!
[ 2026-12-21 22:24:51 ]  -->> OK! DNS a funcionar! google.com = 142.250.184.14
```

O log guarda também as cores. Para o ver colorido: `cat config_rede.log` ou `less -R config_rede.log`.

## Notas

- **Configuração temporária ou permanente.** Os comandos `ip` e `resolvectl` aplicam a configuração só até a máquina reiniciar. No fim, o script pergunta se a configuração deve ficar permanente. Se a resposta for S, cria no NetworkManager uma ligação chamada `config_rede-<interface>`, com prioridade sobre as outras, que é aplicada sempre que a máquina arranca. Para a remover e voltar à configuração anterior:
  ```bash
  sudo nmcli connection delete config_rede-<interface>
  ```
- **NetworkManager.** Se a interface for gerida pelo NetworkManager com DHCP, este pode repor o IP antigo durante a configuração temporária. Para testar sem a opção permanente, retira a interface da gestão do NetworkManager e volta a pô-la no fim:
  ```bash
  sudo nmcli device set <interface> managed no
  sudo nmcli device set <interface> managed yes
  ```
- **Cuidado com a interface principal.** Configurar com dados errados a interface que dá acesso à rede pode deixar a máquina sem ligação. Recomenda-se testar numa interface secundária ou numa máquina virtual.
- A deteção de IP em uso depende de o outro equipamento responder ao ping.

## Relatório

Os testes realizados, com capturas de ecrã de cada validação, estão no [relatório em PDF](testesrealizados-config_rede.sh_pedroribeiro.pdf).

## Autor

Pedro Ribeiro — T0134569 — ATEC, C.CISEG PL 1026
