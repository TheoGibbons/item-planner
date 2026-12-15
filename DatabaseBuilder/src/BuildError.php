<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/** A problem that stops the build, with a message meant for the person running it. */
final class BuildError extends \RuntimeException
{
}
