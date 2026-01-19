#!/usr/bin/env bash

# =============================================================================
# EMAIL OSINT TOOL - Version PROPRE v2.7
# - Affichage HIBP et Epieos UNIQUEMENT si résultat pertinent (pwned ou détecté)
# - Silence total sinon
# - Syntaxe corrigée + robustesse renforcée
# =============================================================================

set -u

# ────────────────────────────────────────────────
# CONFIGURATION - Mets ta clé HIBP ici ou via export
# ────────────────────────────────────────────────
HIBP_API_KEY="${HIBP_API_KEY:-}"   # ← export HIBP_API_KEY=xxx avant lancement

# ────────────────────────────────────────────────
# Couleurs
# ────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
RESET='\033[0m'

# ────────────────────────────────────────────────
# Banners
# ────────────────────────────────────────────────
banner_start() {
    clear
    echo -e "${CYAN}${BOLD}"
    cat << 'EOF'
   _____                 _ _    ____  _____ _____ 
  | ____|_ __ ___   __ _(_) |  / ___|| ____|_   _|
  |  _| | '_ ` _ \ / _` | | |  \___ \|  _|   | |  
  | |___| | | | | | (_| | | |   ___) | |___  | |  
  |_____|_| |_| |_|\__,_|_|_|  |____/|_____| |_|  
EOF
    echo -e "${RESET}"
    echo -e "     ${MAGENTA}Email OSINT - Propre v2.7${RESET}   2026"
    echo ""
}

banner_generate() { echo -e "${GREEN}${BOLD}   [ Génération des emails ]${RESET}\n"; }
banner_check()    { echo -e "${YELLOW}${BOLD}   [ Vérifications multiples ]${RESET}\n"; }

# ────────────────────────────────────────────────
# Barre progression
# ────────────────────────────────────────────────
progress_bar() {
    local percent=$1 width=30
    local filled=$((percent * width / 100))
    local empty=$((width - filled))
    printf "${GREEN}[${RESET}"
    printf "%${filled}s" | tr ' ' '#'
    printf "%${empty}s" | tr ' ' '-'
    printf "${GREEN}]${RESET} ${BOLD}%3d%%${RESET}" "$percent"
}

# ────────────────────────────────────────────────
# Génération
# ────────────────────────────────────────────────
generate_emails() {
    local jour="$1" mois="$2" annee="$3"

    banner_generate

    local display_date="(pas de date)"
    [[ -n "$jour" || -n "$mois" || -n "$annee" ]] && display_date="${jour:-??}/${mois:-??}/${annee:-????}"

    echo -e "${CYAN}Cible : ${BOLD}${prenom} ${nom}${RESET}   date : ${YELLOW}${display_date}${RESET}\n"

    [[ -n "$jour" ]] && jour=$(printf "%02d" "$jour")
    [[ -n "$mois" ]] && mois=$(printf "%02d" "$mois")
    local yy; [[ -n "$annee" ]] && yy=$(printf "%02d" $((annee % 100)))

    local domains=(
        gmail.com yahoo.com hotmail.com outlook.com live.com
        icloud.com protonmail.com zoho.com gmx.com mail.com
        yahoo.fr hotmail.fr free.fr orange.fr laposte.net sfr.fr
    )

    local patterns=(
        "${prenom,,}.${nom,,}" "${nom,,}.${prenom,,}"
        "${prenom,,}_${nom,,}" "${nom,,}_${prenom,,}"
        "${prenom,,}-${nom,,}" "${nom,,}-${prenom,,}"
        "${prenom:0:1}.${nom,,}" "${nom,,}.${prenom:0:1}"
        "${prenom:0:1}${nom,,}"  "${nom,,}${prenom:0:1}"
        "${prenom,,}${nom,,}"    "${nom,,}${prenom,,}"
    )

    if [[ -n "$annee" ]]; then
        patterns+=(
            "${prenom,,}.${nom,,}${annee}" "${prenom,,}.${nom,,}${yy}"
            "${prenom,,}_${nom,,}${annee}" "${prenom,,}_${nom,,}${yy}"
            "${prenom:0:1}.${nom,,}${annee}" "${prenom:0:1}.${nom,,}${yy}"
            "${prenom:0:1}${nom,,}${annee}" "${prenom:0:1}${nom,,}${yy}"
        )
    fi

    if [[ -n "$jour" && -n "$mois" && -n "$annee" ]]; then
        patterns+=(
            "${prenom,,}.${nom,,}${jour}${mois}${annee}"
            "${prenom,,}.${nom,,}${jour}${mois}${yy}"
            "${jour}${mois}${annee}.${prenom,,}"
            "${annee}${mois}${jour}.${prenom,,}"
        )
    fi

    emails=()

    local total_patterns=${#patterns[@]}

    for i in "${!patterns[@]}"; do
        local lp="${patterns[$i]}"
        for dom in "${domains[@]}"; do
            emails+=("${lp}@${dom}")
        done
        printf "  %2d/%d  %-28s  (%d emails)\n" "$((i+1))" "$total_patterns" "${lp:0:28}" "${#domains[@]}"
    done

    echo ""
    echo -e "${GREEN}→ ${#emails[@]} emails générés${RESET}\n"

    echo -e "${CYAN}Domaines de base : ${#domains[@]}${RESET}"
    read -p "Ajouter des domaines ? (o/n) : " add
    if [[ "${add,,}" =~ ^o ]]; then
        echo -e "${YELLOW}Un domaine par ligne (vide = fin)${RESET}"
        while :; do
            read -r dom
            dom="${dom//[[:space:]]/}"
            [[ -z "$dom" ]] && break
            domains+=("$dom")
        done
    fi
}

# ────────────────────────────────────────────────
# Vérification (affichage ultra-propre)
# ────────────────────────────────────────────────
check_emails() {
    [[ ${#emails[@]} -eq 0 ]] && { echo -e "${RED}Aucun email à tester${RESET}"; exit 1; }

    local output="hits_$(date +%Y%m%d_%H%M).txt"
    local tempd="temp_osint_$$"
    mkdir -p "$tempd"
    : > "$output"

    banner_check

    echo -e "${YELLOW}Analyse de ${#emails[@]} adresses${RESET}"
    echo -e "  Seuls les vrais hits s'affichent\n"

    local total=${#emails[@]} proc=0 hits=0

    for email in "${emails[@]}"; do
        ((proc++))
        local pct=$((proc * 100 / total))

        printf "${BLUE}→ %-42s${RESET} " "$email"
        progress_bar "$pct"
        echo ""

        local tmp="$tempd/${email//@/_}.txt"

        # Holehe
        holehe "$email" --only-used --no-color --timeout 12 > "$tmp" 2>/dev/null

        local local_hits=0
        grep '^\[+]' "$tmp" | grep -vE "Email used|Rate limit|Error" | \
        sed 's/^\[+] *//' | while read -r site; do
            site="${site//[[:space:]]/}"
            [[ -n "$site" ]] || continue
            echo -e "     ${GREEN}${BOLD}✓ $site${RESET}"
            echo "$email → $site (Holehe)" >> "$output"
            ((local_hits++))
            ((hits++))
        done

        # HIBP → seulement si pwned
        if [[ -n "$HIBP_API_KEY" ]]; then
            local code resp bc
            code=$(curl -s -o /dev/null -w "%{http_code}" -H "hibp-api-key: $HIBP_API_KEY" \
                        -H "User-Agent: OSINT-Tool-2026" \
                        "https://haveibeenpwned.com/api/v3/breachedaccount/$email" 2>/dev/null)

            if [[ "$code" == "200" ]]; then
                resp=$(curl -s -H "hibp-api-key: $HIBP_API_KEY" \
                            "https://haveibeenpwned.com/api/v3/breachedaccount/$email?truncateResponse=false")
                bc=$(echo "$resp" | jq 'length' 2>/dev/null)
                if [[ -n "$bc" && "$bc" -gt 0 ]]; then
                    echo -e "     ${RED}${BOLD}HIBP : PWNED ($bc)${RESET}"
                    echo "$email → HIBP: $bc breaches" >> "$output"
                fi
            fi
        fi

        # Epieos → seulement si détecté
        local ep=$(curl -s --max-time 12 "https://epieos.com/?email=$email" 2>/dev/null)
        if [[ "$ep" =~ (found|result|Google|Instagram|Facebook|Twitter|Snapchat) ]]; then
            echo -e "     ${GREEN}${BOLD}Epieos : détecté${RESET}"
            echo "$email → Epieos: détecté" >> "$output"
        fi

        rm -f "$tmp"
        sleep $((RANDOM % 12 + 8))
    done

    echo -e "\n${GREEN}──────────────────────────────────────${RESET}"
    echo -e "  Emails testés  : $proc"
    echo -e "  Hits totaux    : $hits"
    echo -e "  Résultats      : ${CYAN}$output${RESET}"

    if ((hits > 0)); then
        echo -e "\n${YELLOW}Top services touchés :${RESET}"
        sort "$output" | uniq -c | sort -nr | head -n 10
    else
        echo -e "\n${YELLOW}Aucun hit détecté${RESET}"
    fi
}

# ────────────────────────────────────────────────
# Début
# ────────────────────────────────────────────────
banner_start

echo -e "${BOLD}Informations${RESET}\n"

read -p "Nom             : " nom
read -p "Prénom          : " prenom
read -p "Jour (JJ)       : " jour
read -p "Mois (MM)       : " mois
read -p "Année (AAAA)    : " annee

nom=$(echo "$nom" | xargs)
prenom=$(echo "$prenom" | xargs)
jour=$(echo "$jour" | xargs)
mois=$(echo "$mois" | xargs)
annee=$(echo "$annee" | xargs)

[[ -z "$nom" || -z "$prenom" ]] && { echo -e "${RED}Nom & Prénom obligatoires${RESET}"; exit 1; }

generate_emails "$jour" "$mois" "$annee"

echo -e "${MAGENTA}→ Lancement vérifications...${RESET}\n"
check_emails

echo -e "\n${MAGENTA}Fini !${RESET}\n"
