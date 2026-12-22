//go:build portal_xray_embed

package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"strconv"
	"time"

	"github.com/xtls/xray-core/app/observatory/command"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
)

// Reads the running native observer; never starts a measurement.
func runPortalObservatory(args []string) {
	if len(args) != 2 {
		fmt.Print(`{"rows":[]}`)
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	conn, err := grpc.NewClient(args[0], grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		fmt.Print(`{"rows":[]}`)
		return
	}
	defer conn.Close()
	result, err := command.NewObservatoryServiceClient(conn).GetOutboundStatus(ctx, &command.GetOutboundStatusRequest{})
	if err != nil {
		fmt.Print(`{"rows":[]}`)
		return
	}
	rows := []map[string]any{}
	for _, s := range result.Status.Status {
		delay := s.Delay
		if !s.Alive {
			delay = -1
		}
		rows = append(rows, map[string]any{"tag": s.OutboundTag, "delay": delay, "alive": s.Alive, "record-id": strconv.FormatInt(s.LastTryTime, 10)})
	}
	json.NewEncoder(os.Stdout).Encode(map[string]any{"rows": rows, "algorithm": args[1]})
}
