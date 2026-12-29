// Added by MaiBan on 2026-12-29: local hardware probe and administrator-only restore.
package main

import (
	"encoding/json"
	"fmt"
	"github.com/charlie0129/batt/pkg/smc"
	"os"
)

func main() {
	c := smc.New()
	if err := c.Open(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	defer c.Close()
	if len(os.Args) == 2 && os.Args[1] == "restore" {
		if os.Geteuid() != 0 {
			fmt.Fprintln(os.Stderr, "restore requires administrator authorization")
			os.Exit(1)
		}
		if c.IsAdapterControlCapable() {
			if err := c.EnableAdapter(); err != nil {
				fmt.Fprintln(os.Stderr, err)
				os.Exit(1)
			}
		}
		if !c.IsChargingControlCapable() {
			fmt.Fprintln(os.Stderr, "unsupported charging controls")
			os.Exit(1)
		}
		if err := c.ResetChargeControl(); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	} else if len(os.Args) > 1 && os.Args[1] != "probe" {
		os.Exit(2)
	}
	enabled, err := c.IsChargingEnabled()
	result := map[string]interface{}{"mode": c.ChargeControlMode(), "supported": c.IsChargingControlCapable(), "chargingEnabled": enabled}
	if err != nil {
		result["readError"] = err.Error()
	}
	for _, key := range []string{"CH0B", "CH0C", "CH0I", "CHTE", "CHIE"} {
		if c.HasKey(key) {
			v, e := c.Read(key)
			if e == nil {
				result[key] = fmt.Sprintf("%x", v.Bytes)
			}
		}
	}
	json.NewEncoder(os.Stdout).Encode(result)
}
