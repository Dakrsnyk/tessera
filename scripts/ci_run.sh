# relance un run tant que GitHub n'a pas de Mac libre ; affiche ensuite les échecs
R=$1; G="-R Dakrsnyk/tessera"
for i in $(seq 1 14); do
  if [ "$(gh run view $R $G --json status --jq .status)" = completed ]; then
    n=$(gh run view $R $G --json jobs --jq '[.jobs[].steps[]]|length')
    [ "${n:-0}" -gt 0 ] && break
    sleep 120; echo "relance $i $(date +%H:%M)"; gh run rerun $R $G; sleep 20
  fi
  gh run watch $R $G --interval 30 > /dev/null 2>&1; sleep 5
done
gh run view $R $G --json conclusion,jobs --jq '.conclusion, (.jobs[].steps[]|select(.conclusion!="skipped")|"\(.name): \(.conclusion)")'
gh run view $R $G --log | grep -vE "\[36;1m" > "$TEMP/run-$R.log"
grep -E "\.swift:[0-9]+:.*error:|Test Case .*failed|Executed [0-9]+ tests" "$TEMP/run-$R.log" | sed "s/^.*Z //" | cut -c1-330 | sort -u | head -50
echo passed $(grep -cE "Test Case .*passed" "$TEMP/run-$R.log")
