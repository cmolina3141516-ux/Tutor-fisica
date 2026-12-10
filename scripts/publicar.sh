#!/usr/bin/env bash
# Publicación de los profesores IA en Cloud Run (proyecto de Nova School, nova-school-f4f9c).
# NUNCA toca Saber 11: cada comando lleva --project nova-school-f4f9c aunque gcloud tenga otro proyecto por defecto.
#
#   bash scripts/publicar.sh probar <profesor> <commit>    Versión nueva SIN estudiantes, etiqueta «prueba», y la revisa.
#   bash scripts/publicar.sh promover <profesor>           Pasa a todos a la última versión (tras revisar la prueba).
#   bash scripts/publicar.sh revertir <profesor> <revisión> Vuelve a una revisión anterior.
#   bash scripts/publicar.sh estado <profesor>             Qué revisión atiende.
#   bash scripts/publicar.sh primera <profesor> <commit>   Crea el servicio y le da todo el tráfico.
#
# Profesores: prueba (Julián de pruebas: clave de OpenAI de pruebas y colecciones prueba_tutor_*),
#             julian, andres, laura, emily, felipe, mateo.
set -euo pipefail
REGION=us-central1
PROJECT=nova-school-f4f9c
SA="profesores-ia@${PROJECT}.iam.gserviceaccount.com"
G() { gcloud run "$@" --region "$REGION" --project "$PROJECT"; }

configurar() {  # define SERVICE, VARS y SECRETS según el profesor
  local base="OPENAI_MODEL=gpt-6-luna,FIRESTORE_PROJECT_ID=${PROJECT}"
  local secretos_prod="OPENAI_API_KEY=openai-api-key:latest,NOVA_TUTOR_SECRET=nova-tutor-secret:latest"
  case "$1" in
    prueba) SERVICE=tutor-julian-prueba; VARS="$base,FIRESTORE_COLLECTION_PREFIX=prueba_tutor_,TUTOR_SUBJECT=physics,TUTOR_NAME=Profesor Julián,SCHOOL_NAME=Innova School"
            SECRETS="OPENAI_API_KEY=openai-api-key-pruebas:latest,NOVA_TUTOR_SECRET=nova-tutor-secret:latest"; return ;;
    julian) SERVICE=tutor-julian; VARS="TUTOR_SUBJECT=physics,TUTOR_NAME=Profesor Julián" ;;
    andres) SERVICE=tutor-andres; VARS="TUTOR_SUBJECT=natural_sciences,TUTOR_NAME=Profesor Andrés" ;;
    laura)  SERVICE=tutor-laura;  VARS="TUTOR_SUBJECT=social_studies,TUTOR_NAME=Profesora Laura" ;;
    emily)  SERVICE=tutor-emily;  VARS="TUTOR_SUBJECT=languages,TUTOR_NAME=Miss Emily" ;;
    felipe) SERVICE=tutor-felipe; VARS="TUTOR_SUBJECT=technology,TUTOR_NAME=Profesor Felipe" ;;
    mateo)  SERVICE=tutor-mateo;  VARS="TUTOR_SUBJECT=critical_reading,TUTOR_NAME=Profesor Mateo" ;;
    *) echo "Profesor desconocido: $1" >&2; exit 1 ;;
  esac
  VARS="$base,FIRESTORE_COLLECTION_PREFIX=tutor_,SCHOOL_NAME=Innova School,$VARS"
  SECRETS="$secretos_prod"
}

revisar() {
  local URL="$1" fallo=0
  for path in / /app.js /api/config; do
    code=$(curl -s -o /dev/null -w '%{http_code}' "$URL$path"); echo "  $path → $code"; [ "$code" = 200 ] || fallo=1
  done
  echo "  profesor: $(curl -s "$URL/api/config" | grep -o '"tutorName":"[^"]*"' || true)"
  code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
    -d '{"code":"JULIAN-NOEX-ISTE-20991231","session_id":"revision-publicacion-0001"}' "$URL/api/access/validate")
  echo "  código inexistente → $code (se espera 403: lee Firestore)"; [ "$code" = 403 ] || fallo=1
  return $fallo
}

desplegar() {  # $1 = commit; el resto, opciones extra de gcloud run deploy
  local COMMIT="$1"; shift
  DIR="${TEMP:-/tmp}/tutor-deploy-$SERVICE-$COMMIT"
  git worktree add --detach "$DIR" "$COMMIT" -q
  trap 'cd - >/dev/null 2>&1; git worktree remove --force "$DIR" 2>/dev/null || true; git worktree prune' EXIT
  ( cd "$DIR" && G deploy "$SERVICE" --source . --allow-unauthenticated --service-account "$SA" \
      --set-env-vars "$VARS" --set-secrets "$SECRETS" --memory 512Mi --max-instances 3 --quiet "$@" )
}

configurar "${2:?Falta el profesor}"
case "${1:-}" in
  primera)
    desplegar "${3:?Falta el commit}"
    URL=$(G services describe "$SERVICE" --format='value(status.url)'); echo "Dirección: $URL"
    revisar "$URL" && echo "PUBLICADO Y REVISADO." || { echo "La revisión encontró fallas." >&2; exit 1; } ;;
  probar)
    desplegar "${3:?Falta el commit}" --no-traffic --tag prueba
    URL=$(G services describe "$SERVICE" --format='value(status.traffic.url)' | tr ';' '\n' | grep -m1 'prueba---')
    echo "Enlace de prueba: $URL"
    revisar "$URL" && echo "PRUEBA OK. Siguiente: bash scripts/publicar.sh promover $2" || { echo "LA PRUEBA FALLÓ." >&2; exit 1; } ;;
  promover)
    G services update-traffic "$SERVICE" --to-latest --quiet
    revisar "$(G services describe "$SERVICE" --format='value(status.url)')" ;;
  revertir)
    G services update-traffic "$SERVICE" --to-revisions "${3:?Falta la revisión}=100" --quiet ;;
  estado)
    G services describe "$SERVICE" --format='yaml(status.url,status.traffic)' ;;
  *) sed -n 2,13p "$0"; exit 1 ;;
esac
