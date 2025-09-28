#!/bin/bash

# MQ Backend Test Script
# Usage: ./test_mq.sh [command] [args...]

SOCKET="/tmp/mq-monitor.sock"
DEFAULT_SERVER="192.168.0.5:6379"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check if socket exists
check_backend() {
    if [[ ! -S "$SOCKET" ]]; then
        echo -e "${RED}Error: MQ Backend not running!${NC}"
        echo "Socket $SOCKET not found."
        echo "Please start the backend service first with: cargo run"
        exit 1
    fi
}

# Send command and get response
send_cmd() {
    local cmd="$1"
    echo -e "${BLUE}→ Sending: $cmd${NC}"
    response=$(echo "$cmd" | socat - UNIX-CONNECT:$SOCKET 2>/dev/null | head -n1)

    if [[ -z "$response" ]]; then
        echo -e "${RED}✗ No response from server${NC}"
        return 1
    fi

    # Parse response
    IFS='|' read -r msg_type timestamp content <<< "$response"

    case "$msg_type" in
        ERROR)
            echo -e "${RED}✗ ERROR: $content${NC}"
            return 1
            ;;
        INFO)
            echo -e "${GREEN}ℹ INFO: $content${NC}"
            ;;
        GET_RESULT)
            echo -e "${GREEN}✓ GET: $content${NC}"
            ;;
        SET_RESULT)
            echo -e "${GREEN}✓ SET: $content${NC}"
            ;;
        PUBLISH_RESULT)
            echo -e "${GREEN}✓ PUBLISH: $content${NC}"
            ;;
        *)
            echo -e "${YELLOW}? $msg_type: $content${NC}"
            ;;
    esac
}

# Subscribe to channel (stays connected)
subscribe() {
    local channel="$1"
    echo -e "${BLUE}→ Subscribing to channel: $channel${NC}"
    echo -e "${YELLOW}Press Ctrl+C to stop...${NC}\n"

    echo "SUBSCRIBE:$channel" | socat - UNIX-CONNECT:$SOCKET | while IFS='|' read -r msg_type timestamp content; do
        case "$msg_type" in
            MSG)
                echo -e "${GREEN}💬 MESSAGE: $content${NC}"
                ;;
            INFO)
                echo -e "${BLUE}ℹ INFO: $content${NC}"
                ;;
            ERROR)
                echo -e "${RED}✗ ERROR: $content${NC}"
                break
                ;;
            *)
                echo -e "${YELLOW}[$msg_type] $content${NC}"
                ;;
        esac
    done
}

# Interactive mode
interactive() {
    echo -e "${GREEN}=== MQ Backend Interactive Mode ===${NC}"
    echo "Commands:"
    echo "  server <host:port>  - Change server"
    echo "  get <key>          - Get value"
    echo "  set <key> <value>  - Set value"
    echo "  pub <channel> <msg> - Publish message"
    echo "  sub <channel>      - Subscribe to channel"
    echo "  test               - Run test suite"
    echo "  help               - Show this help"
    echo "  quit               - Exit"
    echo ""

    while true; do
        read -p "> " cmd args

        case "$cmd" in
            server)
                send_cmd "SET_SERVER:$args"
                ;;
            get)
                send_cmd "GET:$args"
                ;;
            set)
                key=$(echo "$args" | cut -d' ' -f1)
                value=$(echo "$args" | cut -d' ' -f2-)
                send_cmd "SET:$key=$value"
                ;;
            pub|publish)
                channel=$(echo "$args" | cut -d' ' -f1)
                message=$(echo "$args" | cut -d' ' -f2-)
                send_cmd "PUBLISH:$channel=$message"
                ;;
            sub|subscribe)
                subscribe "$args"
                ;;
            test)
                run_tests
                ;;
            help|h|?)
                interactive
                break
                ;;
            quit|exit|q)
                echo "Goodbye!"
                break
                ;;
            "")
                continue
                ;;
            *)
                echo -e "${RED}Unknown command: $cmd${NC}"
                ;;
        esac
    done
}

# Run test suite
run_tests() {
    echo -e "\n${GREEN}=== Running MQ Backend Tests ===${NC}\n"

    # Test 1: Connect to server
    echo -e "${YELLOW}Test 1: Setting server connection${NC}"
    send_cmd "SET_SERVER:$DEFAULT_SERVER"
    echo ""

    # Test 2: Set a value
    echo -e "${YELLOW}Test 2: Setting a key-value pair${NC}"
    send_cmd "SET:test_key=Hello World"
    echo ""

    # Test 3: Get the value
    echo -e "${YELLOW}Test 3: Getting the value back${NC}"
    send_cmd "GET:test_key"
    echo ""

    # Test 4: Get non-existent key
    echo -e "${YELLOW}Test 4: Getting non-existent key${NC}"
    send_cmd "GET:nonexistent"
    echo ""

    # Test 5: Set with expiration
    echo -e "${YELLOW}Test 5: Setting key with 5 second expiration${NC}"
    send_cmd "SET:temp_key=expires_soon,expires=5000"
    echo ""

    # Test 6: Publish a message
    echo -e "${YELLOW}Test 6: Publishing a message${NC}"
    send_cmd "PUBLISH:test_channel=Test message from bash script"
    echo ""

    echo -e "${GREEN}=== All tests completed ===${NC}\n"
}

# Publish messages continuously
publish_loop() {
    local channel="$1"
    local interval="${2:-1}"
    local count=1

    echo -e "${BLUE}Publishing to channel '$channel' every ${interval}s${NC}"
    echo -e "${YELLOW}Press Ctrl+C to stop...${NC}\n"

    while true; do
        message="Message #$count sent at $(date '+%H:%M:%S')"
        send_cmd "PUBLISH:$channel=$message"
        count=$((count + 1))
        sleep "$interval"
    done
}

# Main script logic
main() {
    check_backend

    case "${1:-}" in
        server)
            send_cmd "SET_SERVER:${2:-$DEFAULT_SERVER}"
            ;;
        get)
            send_cmd "GET:$2"
            ;;
        set)
            send_cmd "SET:$2=$3"
            ;;
        pub|publish)
            if [[ "$3" == "--loop" ]]; then
                publish_loop "$2" "${4:-1}"
            else
                send_cmd "PUBLISH:$2=$3"
            fi
            ;;
        sub|subscribe)
            subscribe "$2"
            ;;
        test)
            run_tests
            ;;
        interactive|i)
            interactive
            ;;
        help|--help|-h)
            echo "Usage: $0 [command] [args...]"
            echo ""
            echo "Commands:"
            echo "  server <host:port>      - Set server address"
            echo "  get <key>               - Get value for key"
            echo "  set <key> <value>       - Set key to value"
            echo "  pub <channel> <message> - Publish message"
            echo "  pub <channel> --loop [interval] - Publish continuously"
            echo "  sub <channel>           - Subscribe to channel"
            echo "  test                    - Run test suite"
            echo "  interactive             - Interactive mode"
            echo "  help                    - Show this help"
            echo ""
            echo "Examples:"
            echo "  $0 test"
            echo "  $0 set mykey \"hello world\""
            echo "  $0 get mykey"
            echo "  $0 pub alerts \"System is running\""
            echo "  $0 sub alerts"
            echo "  $0 pub test --loop 2    # Publish every 2 seconds"
            echo "  $0 interactive"
            ;;
        *)
            if [[ -z "$1" ]]; then
                interactive
            else
                echo -e "${RED}Unknown command: $1${NC}"
                echo "Use '$0 help' for usage information"
                exit 1
            fi
            ;;
    esac
}

# Run main function
main "$@"
