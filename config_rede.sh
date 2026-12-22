
#!/bin/bash
#
#config_rede.sh - Automação de Configuração de Rede em Linux com Bash
#Uso: sudo ./config_rede.sh
#Autor: Pedro Ribeiro T0134569 ATEC C.CISEG PL 1026
#

# ---------- Ficheiro onde fica guardado o registo da execução ----------
LOG="/home/pmr/Scripts/config_rede.log"

# ---------- Prefixos aceites ----------
# De /8 a /30: os prefixos usados para endereçar interfaces com gateway
PREFIXO_MIN=8
PREFIXO_MAX=30

# ---------- Cores (códigos ANSI) ----------
VERDE=$'\e[1;32m'
VERMELHO=$'\e[1;31m'
AMARELO=$'\e[1;33m'
CIANO=$'\e[1;36m'
RESET=$'\e[0m'

# ---------- Função que escreve uma mensagem no log, com data e hora ----------
registar() {
   echo "[ $(date '+%Y-%m-%d %H:%M:%S') ] $1" >> "$LOG"
}

# ---------- Funções que mostram uma mensagem no ecrã e a guardam no log ----------
mostrar_erro() {
   echo "${VERMELHO} XXX - ERRO! $1 - XXX ${RESET}"
   registar "${VERMELHO} XXX - ERRO! $1 ${RESET}"
   echo ""
}

mostrar_ok() {
   echo "${VERDE} -->> $1 <<-- ${RESET}"
   registar "${VERDE} -->> OK! $1 ${RESET}"
}

# ---------- Função que mostra o título de uma secção, com moldura ----------
# Centra o texto numa moldura de 37 caracteres
titulo() {
   local TEXTO="$1"
   local LARGURA=33
   local ESQ=$(( (LARGURA - ${#TEXTO}) / 2 ))
   local DIR=$(( LARGURA - ${#TEXTO} - ESQ ))
   echo "${AMARELO}=====================================${RESET}"
   echo "${AMARELO}||$(printf '%*s' $ESQ '')${TEXTO}$(printf '%*s' $DIR '')||${RESET}"
   echo "${AMARELO}=====================================${RESET}"
   echo ""
}

# ---------- Função que verifica se um endereço IPv4 é válido ----------
# Devolve 0 (válido) ou 1 (inválido)
validar_ip() {
   # verifica o formato: 4 grupos de 1 a 3 algarismos separados por pontos
   if [[ ! $1 =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
      return 1
   fi

   # separa o IP pelos pontos em 4 partes
   IFS='.' read -r A B C D <<< "$1"

   for PARTE in $A $B $C $D; do
      # recusa zeros à esquerda (ex.: 010), que alguns programas leem como octal
      if [[ $PARTE =~ ^0[0-9]+$ ]]; then
         return 1
      fi
      # verifica se cada parte vai até 255
      if [ $PARTE -gt 255 ]; then
         return 1
      fi
   done

   # passou todas as verificações
   return 0
}

# ---------- Função que verifica se um IP pertence a uma gama reservada ----------
# Devolve 0 (reservado) ou 1 (pode ser usado)
# 0.x.x.x (esta rede), 127.x.x.x (loopback), 169.254.x.x (link-local),
# 224.x.x.x a 239.x.x.x (multicast) e 240.x.x.x a 255.x.x.x (reservado/broadcast)
ip_reservado() {
   IFS='.' read -r A B C D <<< "$1"
   if [ $A -eq 0 ] || [ $A -eq 127 ] || [ $A -ge 224 ]; then
      return 0
   fi
   if [ $A -eq 169 ] && [ $B -eq 254 ]; then
      return 0
   fi
   return 1
}

# ---------- Funções de cálculo de redes ----------
# Converte um IP (ex.: 192.168.92.150) num único número de 32 bits
ip_para_numero() {
   IFS='.' read -r A B C D <<< "$1"
   echo $(( (A << 24) + (B << 16) + (C << 8) + D ))
}

# Converte um número de 32 bits de volta para o formato A.B.C.D
numero_para_ip() {
   local N=$1
   echo "$(( (N >> 24) & 255 )).$(( (N >> 16) & 255 )).$(( (N >> 8) & 255 )).$(( N & 255 ))"
}

# Converte um prefixo (ex.: 24) na máscara em número (ex.: 255.255.255.0)
prefixo_para_mascara() {
   echo $(( (0xFFFFFFFF << (32 - $1)) & 0xFFFFFFFF ))
}

# Calcula o endereço de rede de um IP com um prefixo
calcular_rede() {
   local IPN MASCARA
   IPN=$(ip_para_numero "$1")
   MASCARA=$(prefixo_para_mascara "$2")
   echo $(( IPN & MASCARA ))
}

# Calcula o endereço de broadcast de um IP com um prefixo
calcular_broadcast() {
   local REDEN MASCARA
   REDEN=$(calcular_rede "$1" "$2")
   MASCARA=$(prefixo_para_mascara "$2")
   echo $(( REDEN | (~MASCARA & 0xFFFFFFFF) ))
}

# ---------- Verifica se o script está a ser executado como root ----------
if [ "$EUID" -ne 0 ]; then
   echo ""
   echo "${VERMELHO} XXX - ERRO! Executar com sudo! - XXX ${RESET}" >&2
   echo ""
   exit 1
fi

# ---------- Título e início do registo ----------
echo ""
titulo "Configuração de Rede"
registar "${AMARELO} -->> Início da Configuração ${RESET}"

# ---------- Pedido e validação dos dados de rede ----------
# Repete todas as perguntas se o utilizador não confirmar as definições
while true; do

   # mostra as interfaces de rede disponíveis
   titulo "Interfaces de Rede"
   ip -br addr
   echo ""

   # escolha da interface (não pode estar vazia, tem de existir e não pode ser a loopback)
   while true; do
      read -p " -->> Escolha a Interface: " INTERFACE
      if [ -z "$INTERFACE" ]; then
         mostrar_erro "Interface em branco! Tente outra vez."
      elif [ ! -d "/sys/class/net/$INTERFACE" ]; then
         mostrar_erro "Interface $INTERFACE não existe! Tente outra vez."
      elif [ "$INTERFACE" = "lo" ]; then
         mostrar_erro "A interface lo é a loopback e não pode ser configurada! Tente outra vez."
      else
         mostrar_ok "Interface $INTERFACE escolhida e validada com sucesso!"
         break
      fi
   done
   echo ""

   titulo "Dados IPv4"

   # endereço IP e prefixo (repete os dois se o IP não for válido para o prefixo)
   while true; do

      # endereço IP
      while true; do
         read -p " -->> Escolha um IP válido: " IP
         if [ -z "$IP" ]; then
            mostrar_erro "IP em branco! Tente outra vez."
         elif ! validar_ip "$IP"; then
            mostrar_erro "IP $IP inválido! Tente outra vez."
         elif ip_reservado "$IP"; then
            mostrar_erro "IP $IP pertence a uma gama reservada! Tente outra vez."
         elif ip -br addr | grep -v "^$INTERFACE " | grep -q " $IP/"; then
            mostrar_erro "IP $IP já está atribuído a outra interface desta máquina! Tente outra vez."
         elif ! ip -br addr show "$INTERFACE" | grep -q " $IP/" && ping -c 1 -W 1 "$IP" > /dev/null 2>&1; then
            mostrar_erro "IP $IP já está a ser usado por outro equipamento da rede! Tente outra vez."
         else
            mostrar_ok "IP $IP escolhido e validado com sucesso!"
            break
         fi
      done
      echo ""

      # prefixo da rede (número inteiro entre PREFIXO_MIN e PREFIXO_MAX)
      while true; do
         read -p " -->> Escolha o Prefixo ($PREFIXO_MIN-$PREFIXO_MAX): " PREFIXO
         if [ -z "$PREFIXO" ]; then
            mostrar_erro "Prefixo em branco! Tente outra vez."
         elif [[ ! $PREFIXO =~ ^[0-9]+$ ]]; then
            mostrar_erro "Prefixo $PREFIXO não é um número! Tente outra vez."
         elif [ $PREFIXO -lt $PREFIXO_MIN ] || [ $PREFIXO -gt $PREFIXO_MAX ]; then
            mostrar_erro "Prefixo $PREFIXO fora do intervalo $PREFIXO_MIN-$PREFIXO_MAX! Tente outra vez."
         else
            mostrar_ok "Prefixo /$PREFIXO escolhido e validado com sucesso!"
            break
         fi
      done
      echo ""

      # calcula a rede, a máscara e o broadcast com o IP e o prefixo escolhidos
      IP_N=$(ip_para_numero "$IP")
      REDE_N=$(calcular_rede "$IP" "$PREFIXO")
      BROADCAST_N=$(calcular_broadcast "$IP" "$PREFIXO")
      REDE=$(numero_para_ip "$REDE_N")
      BROADCAST=$(numero_para_ip "$BROADCAST_N")
      MASCARA=$(numero_para_ip "$(prefixo_para_mascara "$PREFIXO")")

      # o IP não pode ser o endereço de rede nem o de broadcast
      if [ $IP_N -eq $REDE_N ]; then
         mostrar_erro "$IP/$PREFIXO é o endereço da rede, não pode ser dado a uma interface! Escolha o IP e o prefixo outra vez."
      elif [ $IP_N -eq $BROADCAST_N ]; then
         mostrar_erro "$IP/$PREFIXO é o endereço de broadcast, não pode ser dado a uma interface! Escolha o IP e o prefixo outra vez."
      else
         mostrar_ok "Rede $REDE/$PREFIXO (máscara $MASCARA, broadcast $BROADCAST)"
         echo ""
         break
      fi
   done

   # gateway por omissão (tem de estar na mesma rede do IP)
   while true; do
      read -p " -->> Escolha um Gateway válido (rede $REDE/$PREFIXO): " GATEWAY
      if [ -z "$GATEWAY" ]; then
         mostrar_erro "Gateway em branco! Tente outra vez."
      elif ! validar_ip "$GATEWAY"; then
         mostrar_erro "Gateway $GATEWAY inválido! Tente outra vez."
      elif ip_reservado "$GATEWAY"; then
         mostrar_erro "Gateway $GATEWAY pertence a uma gama reservada! Tente outra vez."
      elif [ "$GATEWAY" = "$IP" ]; then
         mostrar_erro "O Gateway não pode ser igual ao IP da interface! Tente outra vez."
      elif [ "$(calcular_rede "$GATEWAY" "$PREFIXO")" -ne "$REDE_N" ]; then
         mostrar_erro "Gateway $GATEWAY não pertence à rede $REDE/$PREFIXO! Tente outra vez."
      elif [ "$(ip_para_numero "$GATEWAY")" -eq "$REDE_N" ] || [ "$(ip_para_numero "$GATEWAY")" -eq "$BROADCAST_N" ]; then
         mostrar_erro "Gateway $GATEWAY é o endereço de rede ou de broadcast! Tente outra vez."
      else
         mostrar_ok "Gateway $GATEWAY escolhido e validado com sucesso!"
         break
      fi
   done
   echo ""

   # servidor DNS primário
   while true; do
      read -p " -->> Escolha um DNS Primário válido: " DNS1
      if [ -z "$DNS1" ]; then
         mostrar_erro "DNS Primário em branco! Tente outra vez."
      elif ! validar_ip "$DNS1"; then
         mostrar_erro "DNS Primário $DNS1 inválido! Tente outra vez."
      elif ip_reservado "$DNS1"; then
         mostrar_erro "DNS Primário $DNS1 pertence a uma gama reservada! Tente outra vez."
      else
         mostrar_ok "DNS Primário $DNS1 escolhido e validado com sucesso!"
         break
      fi
   done
   echo ""

   # servidor DNS secundário (tem de ser diferente do primário)
   while true; do
      read -p " -->> Escolha um DNS Secundário válido: " DNS2
      if [ -z "$DNS2" ]; then
         mostrar_erro "DNS Secundário em branco! Tente outra vez."
      elif ! validar_ip "$DNS2"; then
         mostrar_erro "DNS Secundário $DNS2 inválido! Tente outra vez."
      elif ip_reservado "$DNS2"; then
         mostrar_erro "DNS Secundário $DNS2 pertence a uma gama reservada! Tente outra vez."
      elif [ "$DNS2" = "$DNS1" ]; then
         mostrar_erro "O DNS Secundário tem de ser diferente do Primário! Tente outra vez."
      else
         mostrar_ok "DNS Secundário $DNS2 escolhido e validado com sucesso!"
         break
      fi
   done
   echo ""

   # mostra o resumo dos valores escolhidos
   titulo "Resumo das Definições"
   echo "   ${CIANO}Interface:      ${RESET}$INTERFACE"
   echo "   ${CIANO}IP / Prefixo:   ${RESET}$IP/$PREFIXO"
   echo "   ${CIANO}Máscara:        ${RESET}$MASCARA"
   echo "   ${CIANO}Rede:           ${RESET}$REDE"
   echo "   ${CIANO}Broadcast:      ${RESET}$BROADCAST"
   echo "   ${CIANO}Gateway:        ${RESET}$GATEWAY"
   echo "   ${CIANO}DNS Primário:   ${RESET}$DNS1"
   echo "   ${CIANO}DNS Secundário: ${RESET}$DNS2"
   echo ""

   # pede confirmação (S/N); repete a pergunta se a resposta for inválida
   CONFIRMADO=0
   while true; do
      read -p " -->> Tem a certeza que quer aplicar estas definições? (S/N): " CONFIRMA
      case "$CONFIRMA" in
         S|s)
            mostrar_ok "Definições confirmadas! A aplicar a configuração..."
            CONFIRMADO=1
            break
            ;;
         N|n)
            echo "${VERMELHO} XXX - Definições canceladas! A voltar ao início. - XXX ${RESET}"
            registar "${VERMELHO} XXX - Definições canceladas pelo utilizador. ${RESET}"
            break
            ;;
         *)
            mostrar_erro "Resposta inválida ($CONFIRMA)! Responda S ou N."
            ;;
      esac
   done
   echo ""

   # se confirmou, sai do ciclo e avança; se não, volta ao início das perguntas
   if [ $CONFIRMADO -eq 1 ]; then
      break
   fi

done

# ---------- Aplicação da configuração de rede ----------
titulo "Aplicação da Configuração"

# ativa a interface
if ip link set "$INTERFACE" up > /dev/null 2>&1; then
   mostrar_ok "Interface $INTERFACE ativada com sucesso!"
else
   mostrar_erro "Não foi possível ativar a interface $INTERFACE!"
fi
echo ""

# apaga os endereços IP antigos da interface
if ip addr flush dev "$INTERFACE" > /dev/null 2>&1; then
   mostrar_ok "Endereços antigos da interface $INTERFACE removidos!"
else
   mostrar_erro "Não foi possível remover os endereços antigos de $INTERFACE!"
fi
echo ""

# atribui o endereço IP e o prefixo
if ip addr add "$IP/$PREFIXO" dev "$INTERFACE" > /dev/null 2>&1; then
   mostrar_ok "IP $IP/$PREFIXO atribuído com sucesso!"
else
   mostrar_erro "Não foi possível atribuir o IP $IP/$PREFIXO!"
fi
echo ""

# configura o gateway por omissão
if ip route replace default via "$GATEWAY" dev "$INTERFACE" > /dev/null 2>&1; then
   mostrar_ok "Gateway $GATEWAY configurado com sucesso!"
else
   mostrar_erro "Não foi possível configurar o gateway $GATEWAY!"
fi
echo ""

# configura os servidores DNS
if resolvectl dns "$INTERFACE" "$DNS1" "$DNS2" > /dev/null 2>&1; then
   mostrar_ok "DNS $DNS1 e $DNS2 configurados com sucesso!"
else
   mostrar_erro "Não foi possível configurar os DNS $DNS1 e $DNS2!"
fi
echo ""

# ---------- Testes de conectividade ----------
titulo "Testes de Conectividade"

# contadores de testes com sucesso e com erro
TESTES_OK=0
TESTES_ERRO=0

# verifica se a interface está ativa
ESTADO=$(cat "/sys/class/net/$INTERFACE/operstate" 2>/dev/null)
if [ "$ESTADO" = "up" ]; then
   mostrar_ok "Interface $INTERFACE está ativa! (estado: $ESTADO)"
   TESTES_OK=$((TESTES_OK + 1))
else
   mostrar_erro "Interface $INTERFACE não está ativa! (estado: $ESTADO)"
   TESTES_ERRO=$((TESTES_ERRO + 1))
fi
echo ""

# confirma o endereço IP atribuído
if ip -br addr show "$INTERFACE" | grep -q " $IP/$PREFIXO"; then
   mostrar_ok "IP $IP/$PREFIXO confirmado na interface $INTERFACE!"
   TESTES_OK=$((TESTES_OK + 1))
else
   mostrar_erro "O IP $IP/$PREFIXO não está atribuído a $INTERFACE!"
   TESTES_ERRO=$((TESTES_ERRO + 1))
fi
echo ""

# testa a comunicação com o gateway
echo "${CIANO} A testar o gateway $GATEWAY... ${RESET}"
if ping -c 3 -W 2 "$GATEWAY" > /dev/null 2>&1; then
   mostrar_ok "Gateway $GATEWAY responde ao ping!"
   TESTES_OK=$((TESTES_OK + 1))
else
   mostrar_erro "Gateway $GATEWAY não responde ao ping!"
   TESTES_ERRO=$((TESTES_ERRO + 1))
fi
echo ""

# testa a conectividade com um endereço externo
EXTERNO="8.8.8.8"
echo "${CIANO} A testar o endereço externo $EXTERNO... ${RESET}"
if ping -c 3 -W 2 "$EXTERNO" > /dev/null 2>&1; then
   mostrar_ok "Endereço externo $EXTERNO responde ao ping!"
   TESTES_OK=$((TESTES_OK + 1))
else
   mostrar_erro "Endereço externo $EXTERNO não responde ao ping!"
   TESTES_ERRO=$((TESTES_ERRO + 1))
fi
echo ""

# verifica a resolução de nomes (DNS)
NOME="google.com"
echo "${CIANO} A testar a resolução de $NOME... ${RESET}"
RESULTADO=$(getent hosts "$NOME" | awk '{print $1}' | head -n 1)
if [ -n "$RESULTADO" ]; then
   mostrar_ok "DNS a funcionar! $NOME = $RESULTADO"
   TESTES_OK=$((TESTES_OK + 1))
else
   mostrar_erro "Não foi possível resolver $NOME!"
   TESTES_ERRO=$((TESTES_ERRO + 1))
fi
echo ""

# ---------- Tornar a configuração permanente (opcional) ----------
# Grava a configuração no NetworkManager para ser aplicada sempre que a máquina arranca
titulo "Configuração Permanente"
PERMANENTE="não"
CONEXAO="config_rede-$INTERFACE"

while true; do
   read -p " -->> Deseja tornar esta configuração permanente? (S/N): " RESP_PERM
   case "$RESP_PERM" in
      S|s)
         if ! command -v nmcli > /dev/null 2>&1; then
            # sem NetworkManager não é possível gravar desta forma
            mostrar_erro "O NetworkManager (nmcli) não está instalado! A configuração fica temporária."
         else
            # o NetworkManager tem de voltar a gerir a interface
            nmcli device set "$INTERFACE" managed yes > /dev/null 2>&1

            # apaga uma ligação antiga com o mesmo nome, se existir
            nmcli connection delete id "$CONEXAO" > /dev/null 2>&1

            # cria a ligação com IP fixo, gateway e DNS, com prioridade sobre as outras
            if nmcli connection add type ethernet ifname "$INTERFACE" con-name "$CONEXAO" \
                  ipv4.method manual \
                  ipv4.addresses "$IP/$PREFIXO" \
                  ipv4.gateway "$GATEWAY" \
                  ipv4.dns "$DNS1,$DNS2" \
                  ipv4.ignore-auto-dns yes \
                  connection.autoconnect yes \
                  connection.autoconnect-priority 100 > /dev/null 2>&1; then
               mostrar_ok "Ligação $CONEXAO gravada no NetworkManager!"

               # ativa a ligação gravada
               if nmcli connection up "$CONEXAO" > /dev/null 2>&1; then
                  mostrar_ok "Ligação $CONEXAO ativada! A configuração mantém-se ao reiniciar."
                  PERMANENTE="sim ($CONEXAO)"
               else
                  mostrar_erro "A ligação $CONEXAO foi gravada mas não foi possível ativá-la!"
               fi
            else
               mostrar_erro "Não foi possível gravar a ligação $CONEXAO no NetworkManager!"
            fi
         fi
         break
         ;;
      N|n)
         echo "${CIANO} -->> A configuração fica temporária (perde-se ao reiniciar). <<-- ${RESET}"
         registar "${CIANO} -->> Configuração mantida temporária pelo utilizador. ${RESET}"
         break
         ;;
      *)
         mostrar_erro "Resposta inválida ($RESP_PERM)! Responda S ou N."
         ;;
   esac
done
echo ""

# ---------- Resumo da configuração aplicada ----------
titulo "Resumo da Configuração"
echo "   ${CIANO}Interface:      ${RESET}$INTERFACE ($ESTADO)"
echo "   ${CIANO}IP / Prefixo:   ${RESET}$IP/$PREFIXO"
echo "   ${CIANO}Máscara:        ${RESET}$MASCARA"
echo "   ${CIANO}Rede:           ${RESET}$REDE"
echo "   ${CIANO}Broadcast:      ${RESET}$BROADCAST"
echo "   ${CIANO}Gateway:        ${RESET}$GATEWAY"
echo "   ${CIANO}DNS Primário:   ${RESET}$DNS1"
echo "   ${CIANO}DNS Secundário: ${RESET}$DNS2"
echo ""
echo "   ${CIANO}Permanente:     ${RESET}$PERMANENTE"
echo ""
echo "   ${CIANO}Testes com sucesso: ${RESET}$TESTES_OK de $((TESTES_OK + TESTES_ERRO))"
echo "   ${CIANO}Testes com erro:    ${RESET}$TESTES_ERRO"
echo ""
echo "   ${CIANO}Registo guardado em: ${RESET}$LOG"
echo ""

registar "${CIANO} -->> Resumo: $INTERFACE $IP/$PREFIXO rede $REDE gw $GATEWAY dns $DNS1 $DNS2 ${RESET}"
registar "${CIANO} -->> Configuração permanente: $PERMANENTE ${RESET}"
registar "${CIANO} -->> Testes: $TESTES_OK com sucesso, $TESTES_ERRO com erro ${RESET}"

# termina com sucesso se todos os testes passaram, ou com erro se algum falhou
if [ $TESTES_ERRO -eq 0 ]; then
   echo "${VERDE} -->> Configuração concluída com sucesso! <<-- ${RESET}"
   registar "${VERDE} -->> Fim da Configuração - concluída com sucesso ${RESET}"
   echo ""
   exit 0
else
   echo "${VERMELHO} XXX - Configuração concluída com $TESTES_ERRO erro(s)! Consulte o log. - XXX ${RESET}"
   registar "${VERMELHO} XXX - Fim da Configuração - concluída com $TESTES_ERRO erro(s) ${RESET}"
   echo ""
   exit 1
fi
