#!/bin/bash

## PRE INSTALLATION OPERATIONS

source $RECEIVER_BASH_DIRECTORY/variables.sh
source $RECEIVER_BASH_DIRECTORY/functions.sh

clear
log_project_title
log_title_heading "Setting up the PlaneTrack feeder client"
log_title_message "------------------------------------------------------------------------------"
if ! whiptail --backtitle "${RECEIVER_PROJECT_TITLE}" \
              --title "PlaneTrack Feeder Client Setup" \
              --yesno "The PlaneTrack feeder takes data from a local dump1090 or readsb instance and shares this with PlaneTrack, an independent flight tracker (a commercial service with a free tier). No account is needed to feed. For more information please see their website:\n\n  https://planetrack.ai/feed.html\n\nContinue setup by installing the PlaneTrack feeder?" \
              15 78; then
    echo ""
    log_alert_heading "INSTALLATION HALTED"
    log_alert_message "Setup has been halted at the request of the user"
    echo ""
    log_title_message "------------------------------------------------------------------------------"
    log_title_heading "PlaneTrack feeder setup halted"
    echo ""
    exit 1
fi


## CHECK FOR PREREQUISITE PACKAGES

log_heading "Installing packages needed by the PlaneTrack feeder"

check_package net-tools
check_package wget


## DOWNLOAD AND EXECUTE THE PLANETRACK CLIENT INSTALL SCRIPT

log_heading "Beginning the PlaneTrack feeder installation process"

log_message "Informing the user of how the installation process will work"
whiptail --backtitle "${RECEIVER_PROJECT_TITLE}" \
         --title "PlaneTrack Client Setup" \
         --msgbox "A script supplied by PlaneTrack will be used in order to install or upgrade this system. It builds readsb and mlat-client from source, which takes a few minutes. Interaction with the script executed will be required in order to complete the installation: it asks if MLAT should be turned on, which needs the exact position of your antenna." \
         12 78

if [[ ! -d $RECEIVER_BUILD_DIRECTORY/planetrack ]]; then
    log_message "Creating the PlaneTrack build directory"
    echo ""
    mkdir -v $RECEIVER_BUILD_DIRECTORY/planetrack 2>&1 | log_pipe
    echo ""
fi
log_message "Entering the PlaneTrack build directory"
cd $RECEIVER_BUILD_DIRECTORY/planetrack

log_message "Downloading the PlaneTrack feeder installation script"
echo ""
wget -v -O $RECEIVER_BUILD_DIRECTORY/planetrack/install.sh https://planetrack.ai/install.sh 2>&1 | log_pipe

# The last line of the script is a marker, so a failed or cut off download is never executed.
if ! grep -q '^# PT_INSTALL_SH_END' $RECEIVER_BUILD_DIRECTORY/planetrack/install.sh 2>/dev/null; then
    echo ""
    log_alert_heading "INSTALLATION HALTED"
    log_alert_message "The PlaneTrack feeder installation script could not be downloaded from https://planetrack.ai/install.sh"
    echo ""
    log_title_message "------------------------------------------------------------------------------"
    log_title_heading "PlaneTrack feeder setup halted"
    echo ""
    read -p "Press enter to continue..." discard
    exit 1
fi

log_message "Executing the PlaneTrack feeder installation script"
echo ""
if ! sudo bash $RECEIVER_BUILD_DIRECTORY/planetrack/install.sh; then
    echo ""
    log_alert_heading "INSTALLATION HALTED"
    log_alert_message "The PlaneTrack feeder installation script did not finish"
    log_alert_message "Its messages above say why, and its log is kept in /usr/local/share/planetrack/install.log"
    echo ""
    log_title_message "------------------------------------------------------------------------------"
    log_title_heading "PlaneTrack feeder setup halted"
    echo ""
    read -p "Press enter to continue..." discard
    exit 1
fi
echo ""


## CHECK THE STATUS OF THE CLIENT

log_heading "Checking if the receiver is now feeding PlaneTrack"

# MLAT is optional in the PlaneTrack installer, so only expect its connection when the service is enabled.
mlat_expected="false"
if systemctl is-enabled --quiet planetrack-mlat.service 2>/dev/null; then
    mlat_expected="true"
    log_message "Waiting up to 30 seconds for connections to feed.planetrack.ai on ports 30004 and 31090"
else
    log_message "Waiting up to 30 seconds for a connection to feed.planetrack.ai on port 30004 (MLAT is turned off)"
fi
feed_ips=`getent ahosts feed.planetrack.ai | awk '{ print $1 }' | sort -u`
feed_connected="false"
for attempt in {1..6}; do
    netstat_output=`netstat -t -n`
    adsb_connected="false"
    mlat_connected="false"
    for feed_ip in $feed_ips; do
        if echo "${netstat_output}" | grep -qE "[[:space:]]${feed_ip//./\\.}:30004[[:space:]]+ESTABLISHED"; then
            adsb_connected="true"
        fi
        if echo "${netstat_output}" | grep -qE "[[:space:]]${feed_ip//./\\.}:31090[[:space:]]+ESTABLISHED"; then
            mlat_connected="true"
        fi
    done
    if [[ "${adsb_connected}" == "true" && ( "${mlat_expected}" == "false" || "${mlat_connected}" == "true" ) ]]; then
        feed_connected="true"
        break
    fi
    sleep 5
done
if [[ "${feed_connected}" == "true" ]]; then
    log_message "This device appears to be connected to PlaneTrack"
else
    echo ""
    log_alert_message "The receiver does not appear to be feeding PlaneTrack at this time"
    log_alert_message "Please reboot your device and run the command 'netstat -t -n | grep -E '30004|31090'' to see if a connection has been established"
    log_alert_message "If the issue persists send the last 20 lines given by the following commands to support@planetrack.ai"
    log_alert_message "  'sudo journalctl -u planetrack-feed --no-pager'"
    log_alert_message "  'sudo journalctl -u planetrack-mlat --no-pager'"
fi


## POST INSTALLATION OPERATIONS

# The installer prints a link for this station. Repeat it here, as the dialog covers the installer's output.
status_page="https://planetrack.ai/myip"
station_uuid=`head -n 1 /usr/local/share/planetrack/planetrack-uuid 2>/dev/null`
if [[ "${station_uuid}" =~ ^[0-9a-fA-F-]{36}$ ]]; then
    status_page="https://planetrack.ai/myip?uuid=${station_uuid}"
fi

whiptail --backtitle "${RECEIVER_PROJECT_TITLE}" \
         --title "PlaneTrack Client Setup Complete" \
         --msgbox "Setup of the PlaneTrack feeder is now complete. You can check your feeder status at:\n\n  ${status_page}\n\nLinking the station to a PlaneTrack account on that page is optional." \
         13 78


## SETUP COMPLETE

log_message "Returning to ${RECEIVER_PROJECT_TITLE} root directory"
cd $RECEIVER_ROOT_DIRECTORY

echo ""
log_title_message "------------------------------------------------------------------------------"
log_title_heading "PlaneTrack feeder setup is complete"
echo ""
read -p "Press enter to continue..." discard

exit 0
