source .env

if [ -d "$POSTGRES_IMAGEDIR" ]; then
    echo "Inicjalizacja katalogu PostgreSQL."
    mkdir -p "$POSTGRES_IMAGEDIR"
fi

# Postawienie postgresa na dockerze w odpowiedniej podsieci

