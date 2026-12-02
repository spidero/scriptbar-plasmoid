#!/usr/bin/env bash
# Script Bar / xbar example: several lines before "---" rotate in the panel.
for zone in Europe/Warsaw America/New_York Asia/Tokyo; do
    echo "${zone#*/}: $(TZ=$zone date +%H:%M) | iconName=clock"
done
echo "---"
for zone in Europe/London Europe/Warsaw America/New_York America/Los_Angeles Asia/Tokyo Australia/Sydney; do
    echo "$(TZ=$zone date '+%a %H:%M')  ${zone#*/} | font=monospace"
done
echo "---"
echo "Time zones on Wikipedia | href=https://en.wikipedia.org/wiki/List_of_tz_database_time_zones iconName=internet-web-browser"
