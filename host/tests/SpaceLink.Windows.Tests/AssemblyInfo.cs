// These tests share one display and one GPU encoder. Desktop Duplication
// allows one duplication of an output per process at a time, so the test
// classes must not run in parallel.
[assembly: Xunit.CollectionBehavior(DisableTestParallelization = true)]
