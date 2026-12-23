#!/bin/sh
# Enforce a two-hour wall-clock budget for all test stages.
timeout -k 5s 7200s sh jena-temperature/run_all_tests.sh
status=$?
if [ "$status" -eq 0 ]; then
  echo "JOB COMPLETE: all evaluations completed within the time budget."
elif [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; then
  echo "TIME LIMIT REACHED: two-hour budget expired; completed models and results remain saved."
else
  echo "JOB FAILED: exit status $status; inspect earlier log messages."
fi
exit "$status"
