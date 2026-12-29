#!/bin/bash

## PRE INSTALLATION OPERATIONS

source $RECEIVER_BASH_DIRECTORY/variables.sh
source $RECEIVER_BASH_DIRECTORY/functions.sh

readsb_config="/etc/default/readsb"

function halt_setup() {
    echo ""
    log_alert_heading "INSTALLATION HALTED"
    log_alert_message "${1}"
    echo ""
    log_title_message "------------------------------------------------------------------------------"
    log_title_heading "Koluje feeder setup halted"
    echo ""
    read -p "Press enter to continue..." discard
    exit 1
}

clear
log_project_title
log_title_heading "Setting up the Koluje feeder"
log_title_message "------------------------------------------------------------------------------"
if ! whiptail --backtitle "${RECEIVER_PROJECT_TITLE}" \
              --title "Koluje Feeder Setup" \
              --yesno "Koluje shows live traffic on 3D miniatures of airports. It is a commercial service that is free for feeders, and no account is needed to feed. For more information please see their website:\n\n  https://adsb.koluje.pl\n\nNothing extra is installed. One outgoing connection is added to the network options of your readsb decoder. MLAT is not offered.\n\nContinue setup by adding the Koluje feed?" \
              18 78; then
    halt_setup "Setup has been halted at the request of the user"
fi


## CHECK THAT READSB IS THE DECODER IN USE

log_heading "Checking the decoder"

if [[ $(dpkg-query -W -f='${STATUS}' readsb 2>/dev/null | grep -c "ok installed") -eq 0 ]] || ! grep -q '^NET_OPTIONS=".*"[[:space:]]*$' $readsb_config 2>/dev/null; then
    halt_setup "The Koluje feed needs the readsb decoder with NET_OPTIONS set in ${readsb_config}"
fi
log_message "Readsb is installed"


## ADD THE CONNECTION TO THE READSB CONFIGURATION

log_heading "Configuring readsb"

config_changed="false"
if grep -q '^NET_OPTIONS=.*feed\.koluje\.pl,30004' $readsb_config; then
    log_message "The connection to feed.koluje.pl is already present"
else
    log_message "Backing up ${readsb_config} to ${readsb_config}.koluje-backup"
    sudo cp -p $readsb_config $readsb_config.koluje-backup

    log_message "Adding the connection to feed.koluje.pl"
    station_uuid=`cat /proc/sys/kernel/random/uuid`
    sudo sed -i -E "s/^(NET_OPTIONS=\".*)\"[[:space:]]*$/\1 --net-connector=feed.koluje.pl,30004,beast_reduce_plus_out,uuid=${station_uuid}\"/" $readsb_config

    if ! grep -q "^NET_OPTIONS=.*feed\.koluje\.pl,30004,beast_reduce_plus_out,uuid=${station_uuid}\"$" $readsb_config; then
        sudo cp -p $readsb_config.koluje-backup $readsb_config
        halt_setup "The readsb configuration could not be updated and has been restored"
    fi
    config_changed="true"
fi
station_uuid=`sed -n -E 's/^NET_OPTIONS=.*feed\.koluje\.pl,30004,[^ "]*uuid=([0-9a-fA-F-]{36}).*/\1/p' $readsb_config`

if [[ "${config_changed}" == "true" ]]; then
    log_message "Restarting readsb"
    if ! sudo systemctl restart readsb; then
        sudo cp -p $readsb_config.koluje-backup $readsb_config
        sudo systemctl restart readsb
        halt_setup "Readsb did not restart, so the previous configuration has been restored"
    fi
fi


## CHECK THE STATUS OF THE FEED

log_heading "Checking if the receiver is now feeding Koluje"

log_message "Waiting up to 30 seconds for a connection to feed.koluje.pl on port 30004"
feed_connected="false"
for attempt in {1..6}; do
    for feed_ip in `getent ahosts feed.koluje.pl | awk '{ print $1 }' | sort -u`; do
        if ss -H -t -n state established | grep -qE "[[:space:]]\\[?${feed_ip//./\\.}\\]?:30004[[:space:]]*$"; then
            feed_connected="true"
        fi
    done
    if [[ "${feed_connected}" == "true" ]]; then
        break
    fi
    sleep 5
done
if [[ "${feed_connected}" == "true" ]]; then
    log_message "This device appears to be connected to Koluje"
else
    log_alert_message "The receiver does not appear to be feeding Koluje at this time"
    log_alert_message "Please check the output of 'sudo journalctl -u readsb --no-pager'"
fi


## POST INSTALLATION OPERATIONS

status_page="https://adsb.koluje.pl/status"
if [[ -n "${station_uuid}" ]]; then
    status_page="${status_page}#uuid=${station_uuid}"
fi

whiptail --backtitle "${RECEIVER_PROJECT_TITLE}" \
         --title "Koluje Feeder Setup Complete" \
         --msgbox "Setup of the Koluje feed is now complete. You can check your feed at:\n\n  ${status_page}\n\nTo stop feeding, remove the feed.koluje.pl entry from NET_OPTIONS in ${readsb_config} and restart readsb." \
         15 90


## SETUP COMPLETE

log_message "Returning to ${RECEIVER_PROJECT_TITLE} root directory"
cd $RECEIVER_ROOT_DIRECTORY

echo ""
log_title_message "------------------------------------------------------------------------------"
log_title_heading "Koluje feeder setup is complete"
echo ""
read -p "Press enter to continue..." discard

exit 0
