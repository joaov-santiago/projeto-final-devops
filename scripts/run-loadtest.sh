#!/usr/bin/env bash
# Cenário 3: teste de carga (150 threads x 10 repetições)
set -e
rm -rf jmeter/report jmeter/results.jtl
./apache-jmeter-5.6.3/bin/jmeter -n -t jmeter/quickpizza.jmx -l jmeter/results.jtl -e -o jmeter/report
echo "Relatório em jmeter/report/index.html"
