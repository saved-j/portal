package ping

import (
	"context"
	"errors"
	"time"
)

// FirstAnswer uses a fresh timeout for each method. A failed alternative must
// not spend the native method's budget. Cancellation, however, stops the chain.
// native is supplied by the caller: the core retains its own HTTP measurement.
func FirstAnswer(ctx context.Context, algorithm string, timeout time.Duration,
	alternative func(context.Context, string) (time.Duration, error),
	native func(context.Context) (time.Duration, error),
) (time.Duration, error) {
	var methods []string
	switch algorithm {
	case "beautiful":
		methods = []string{"beautiful", "normal", "native"}
	case "normal":
		methods = []string{"normal", "native"}
	case "native":
		methods = []string{"native"}
	default:
		return 0, errors.New("unknown ping algorithm")
	}
	var err error
	for _, method := range methods {
		if ctx.Err() != nil {
			return 0, ctx.Err()
		}
		attempt, cancel := context.WithTimeout(ctx, timeout)
		var elapsed time.Duration
		if method == "native" {
			elapsed, err = native(attempt)
		} else {
			elapsed, err = alternative(attempt, method)
		}
		cancel()
		if ctx.Err() != nil {
			return 0, ctx.Err()
		}
		if err == nil && elapsed > 0 {
			// The wire/UI unit is milliseconds; a real sub-ms response is still
			// an answer, not a failure that should spend another probe's budget.
			if elapsed < time.Millisecond {
				elapsed = time.Millisecond
			}
			return elapsed, nil
		}
	}
	if err == nil {
		err = errors.New("no ping method returned a positive delay")
	}
	return 0, err
}
