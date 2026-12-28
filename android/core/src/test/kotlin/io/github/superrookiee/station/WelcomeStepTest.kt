package io.github.superrookiee.station

import io.github.superrookiee.station.model.WelcomeStep
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// 처음 실행 안내가 어느 단계에서 시작하고 어디로 넘어가는지 본다.
class WelcomeStepTest {
    @Test
    fun stepsRunFromPermissionsToFavorite() {
        assertEquals(WelcomeStep.THEME, WelcomeStep.PERMISSIONS.next)
        assertEquals(WelcomeStep.FONT, WelcomeStep.THEME.next)
        assertEquals(WelcomeStep.FAVORITE, WelcomeStep.FONT.next)
        assertNull(WelcomeStep.FAVORITE.next)
    }

    // 권한은 다시 물을 수 없으므로 테마에서는 되돌아갈 곳이 없다.
    @Test
    fun backNeverReturnsToPermissions() {
        assertNull(WelcomeStep.PERMISSIONS.previous)
        assertNull(WelcomeStep.THEME.previous)
        assertEquals(WelcomeStep.THEME, WelcomeStep.FONT.previous)
        assertEquals(WelcomeStep.FONT, WelcomeStep.FAVORITE.previous)
    }

    @Test
    fun freshInstallStartsWithPermissions() {
        assertEquals(WelcomeStep.PERMISSIONS, WelcomeStep.resume(finished = false, saved = null, canAskPermissions = true))
    }

    @Test
    fun finishedGuideIsNotShownAgain() {
        assertNull(WelcomeStep.resume(finished = true, saved = null, canAskPermissions = true))
        assertNull(WelcomeStep.resume(finished = true, saved = WelcomeStep.FONT.ordinal, canAskPermissions = false))
    }

    // 이 안내가 생기기 전부터 쓰던 사람은 권한에 이미 답했고 적어 둔 단계가 없다.
    @Test
    fun existingUserIsNotGuided() {
        assertNull(WelcomeStep.resume(finished = false, saved = null, canAskPermissions = false))
    }

    @Test
    fun interruptedGuideResumesWhereItStopped() {
        assertEquals(WelcomeStep.FONT, WelcomeStep.resume(finished = false, saved = WelcomeStep.FONT.ordinal, canAskPermissions = false))
        // 권한을 거절했어도 적어 둔 단계가 있으면 권한으로 돌아가지 않는다.
        assertEquals(WelcomeStep.FAVORITE, WelcomeStep.resume(finished = false, saved = WelcomeStep.FAVORITE.ordinal, canAskPermissions = true))
        // 알 수 없는 값이 적혀 있으면 없는 것으로 본다.
        assertNull(WelcomeStep.resume(finished = false, saved = 99, canAskPermissions = false))
    }
}
