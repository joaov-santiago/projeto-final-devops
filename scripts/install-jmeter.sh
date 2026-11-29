#!/usr/bin/env bash
set -e
sudo apt-get update && sudo apt-get install -y default-jre-headless
[ -d apache-jmeter-5.6.3 ] || { wget -q https://archive.apache.org/dist/jmeter/binaries/apache-jmeter-5.6.3.tgz && tar xzf apache-jmeter-5.6.3.tgz; }
echo "JMeter instalado em ./apache-jmeter-5.6.3"
