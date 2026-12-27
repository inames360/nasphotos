# Loads all parts. NP_SIM (PC test only) can replace single parts with a simulation.
for part in common android nas photos worker run; do
  if [ -n "$NP_SIM" ] && [ -f "$NP_SIM/$part.sh" ]; then . "$NP_SIM/$part.sh"; else . "$NP_MOD/lib/$part.sh"; fi
done
db_init
