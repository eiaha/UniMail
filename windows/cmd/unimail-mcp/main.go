package main

import (
	"bufio"
	"context"
	"fmt"
	"os"

	"unimail-windows/internal/security"
	"unimail-windows/internal/services"
	"unimail-windows/internal/store"
)

func main() {
	dataDir := security.ActiveDataDir()
	st, err := store.Open(dataDir)
	if err != nil {
		fmt.Fprintf(os.Stderr, "unimail-mcp: failed to open store: %v\n", err)
		os.Exit(1)
	}
	defer st.Close()

	vault, err := security.NewVault(dataDir)
	if err != nil {
		fmt.Fprintf(os.Stderr, "unimail-mcp: failed to open vault: %v\n", err)
		os.Exit(1)
	}

	engine := services.NewSyncEngine(st, vault, nil)
	handler := services.NewMCPHandler(st, engine)

	scanner := bufio.NewScanner(os.Stdin)
	scanner.Buffer(make([]byte, 0, 64*1024), 10*1024*1024)
	ctx := context.Background()

	for scanner.Scan() {
		resp := handler.HandleLine(ctx, scanner.Text())
		if resp != nil {
			_, _ = os.Stdout.Write(resp)
			_, _ = os.Stdout.Write([]byte("\n"))
		}
	}
}
