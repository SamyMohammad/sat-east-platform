/// How a practice rep ended. `missed` is any rep not correct on the first
/// try: a miss then correct, or the answer was revealed. `answeredEarlier`
/// is a rep finished before the set was resumed: the server does not say
/// how it went, so it is drawn as plain progress.
enum RepOutcome { firstTry, missed, answeredEarlier }
