#!/bin/bash
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/deploy_wordpress.sh" root
