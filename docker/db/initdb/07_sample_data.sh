#!/bin/bash
# Sourced by the MySQL entrypoint on the first start.
# Demo data only when SC_LOAD_SAMPLE_DATA=1 (evaluation, never for a company's real data).
if [ "${SC_LOAD_SAMPLE_DATA:-0}" = "1" ]; then
    mysql_note "Sewing City: loading the demo data"
    docker_process_sql < /opt/sewing-city/sql/07_sample_data.sql
else
    mysql_note "Sewing City: no demo data (SC_LOAD_SAMPLE_DATA=0)"
fi
