//go:build portal_xray_embed

package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"os"
)

func runMeasureServe() {
	// Xray's console logger writes to os.Stdout. Reserve the original pipe
	// exclusively for replies, even while the core is starting or closing.
	out := os.Stdout
	os.Stdout = os.Stderr
	serveMeasure(os.Stdin, out)
}

// One line in flight per process: MeasureTags owns a single global instance
// slot and closes that instance before returning. Only the executable stays
// warm. EOF (including loss of the parent) or a bad frame ends the session.
func serveMeasure(in io.Reader, out io.Writer) {
	if _, err := fmt.Fprintln(out, "portal-measure-v1"); err != nil {
		return
	}
	scanner := bufio.NewScanner(in)
	scanner.Buffer(nil, 8<<20)
	for scanner.Scan() {
		var req struct {
			ID        int64    `json:"id"`
			Config    string   `json:"config"`
			Tags      []string `json:"tags"`
			URL       string   `json:"url"`
			TimeoutMs int      `json:"timeoutMs"`
		}
		err := json.Unmarshal(scanner.Bytes(), &req)
		clear(scanner.Bytes()) // don't retain the last document in the idle scanner
		if err != nil || req.ID <= 0 || len(req.Tags) > measureMaxLimit {
			return
		}
		tags, _ := json.Marshal(req.Tags)
		result := measureSweep(req.Config, string(tags), req.URL, req.TimeoutMs, 0)
		if _, err := fmt.Fprintf(out, `{"id":%d,"result":%s}`+"\n", req.ID, result); err != nil {
			return
		}
	}
}
