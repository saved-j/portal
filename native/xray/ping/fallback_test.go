package ping

import (
	"context"
	"errors"
	"reflect"
	"testing"
	"time"
)

func TestElevationReturnsFirstPositiveAnswer(t *testing.T) {
	for _, tc := range []struct {
		name, start string
		answers     []time.Duration
		wantMethods []string
		want        time.Duration
	}{
		{"beautiful succeeds", "beautiful", []time.Duration{9, 3, 1}, []string{"beautiful"}, 9},
		{"beautiful to normal", "beautiful", []time.Duration{0, 7, 2}, []string{"beautiful", "normal"}, 7},
		{"beautiful to true", "beautiful", []time.Duration{0, 0, 5}, []string{"beautiful", "normal", "native"}, 5},
		{"beautiful no answer", "beautiful", []time.Duration{0, 0, 0}, []string{"beautiful", "normal", "native"}, 0},
		{"normal succeeds", "normal", []time.Duration{8, 1}, []string{"normal"}, 8},
		{"normal to true", "normal", []time.Duration{0, 4}, []string{"normal", "native"}, 4},
		{"normal no answer", "normal", []time.Duration{0, 0}, []string{"normal", "native"}, 0},
		{"true succeeds", "native", []time.Duration{6}, []string{"native"}, 6},
		{"true no answer", "native", []time.Duration{0}, []string{"native"}, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			for _, failWithError := range []bool{false, true} {
				var called []string
				probe := func(_ context.Context, method string) (time.Duration, error) {
					d := tc.answers[len(called)]
					called = append(called, method)
					if d == 0 && failWithError {
						return 0, errors.New("no response")
					}
					return d * time.Millisecond, nil
				}
				got, err := FirstAnswer(context.Background(), tc.start, time.Second, probe, func(ctx context.Context) (time.Duration, error) { return probe(ctx, "native") })
				if got != tc.want*time.Millisecond || !reflect.DeepEqual(called, tc.wantMethods) || (err != nil) != (tc.want == 0) {
					t.Fatalf("got %v, %v, %v; want %v, %v", got, err, called, tc.want, tc.wantMethods)
				}
			}
		})
	}
}

func TestTimedOutAttemptLeavesBudgetForFallback(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 300*time.Millisecond)
	defer cancel()
	var called []string
	probe := func(attempt context.Context, method string) (time.Duration, error) {
		called = append(called, method)
		if method == "native" {
			return 42 * time.Millisecond, nil
		}
		<-attempt.Done()
		return 0, attempt.Err()
	}
	got, err := FirstAnswer(ctx, "beautiful", 30*time.Millisecond, probe, func(ctx context.Context) (time.Duration, error) { return probe(ctx, "native") })
	if got != 42*time.Millisecond || err != nil || len(called) != 3 {
		t.Fatalf("got %v, %v, %v", got, err, called)
	}
}

func TestCancellationStopsElevation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	calls := 0
	got, err := FirstAnswer(ctx, "beautiful", time.Second, func(context.Context, string) (time.Duration, error) {
		calls++
		cancel()
		return 0, context.Canceled
	}, func(context.Context) (time.Duration, error) { t.Fatal("native after cancellation"); return 0, nil })
	if got != 0 || !errors.Is(err, context.Canceled) || calls != 1 {
		t.Fatalf("got %v, %v, %d", got, err, calls)
	}
}

func TestNativeNeverEntersAlternativeProbe(t *testing.T) {
	got, err := FirstAnswer(context.Background(), "native", time.Second, func(context.Context, string) (time.Duration, error) {
		t.Fatal("native must stay in the core")
		return 0, nil
	}, func(context.Context) (time.Duration, error) { return 12 * time.Millisecond, nil })
	if got != 12*time.Millisecond || err != nil {
		t.Fatalf("%v %v", got, err)
	}
}

func TestPositiveSubMillisecondAnswerIsNotLost(t *testing.T) {
	got, err := FirstAnswer(context.Background(), "normal", time.Second,
		func(context.Context, string) (time.Duration, error) { return 100 * time.Microsecond, nil },
		func(context.Context) (time.Duration, error) { t.Fatal("unnecessary fallback"); return 0, nil })
	if err != nil || got != time.Millisecond {
		t.Fatalf("%v %v", got, err)
	}
}
