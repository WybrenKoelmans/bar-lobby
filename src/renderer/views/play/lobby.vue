<!--
SPDX-FileCopyrightText: 2025 The BAR Lobby Authors

SPDX-License-Identifier: MIT
-->

<route lang="json5">
{ props: true, meta: { title: "Lobby", hide: true, transition: { name: "slide-left" } } }
</route>

<template>
    <div class="margin-xl flex flex-col">
        <div class="flex flex-row gap-xl">
            <Button @click="leaveLobby()"> <!-- this could be a back without leaving the lobby in the future -->
                <Icon :icon="arrowLeftIcon" height="18" />
            </Button>
            <div v-if="!isEditingLobbyName" class="flex flex-row">
                <h2>{{ lobbyStore.activeLobby?.name }}</h2>
                <Button @click="isEditingLobbyName = true">
                    <Icon :icon="pencilOutlineIcon" height="18" />
                </Button>
            </div>
            <div v-else class="flex flex-row">
                <Textbox v-model="newLobbyName" />
                <Button @click="saveUpdatedLobbyname()">Save</Button>
            </div>
        </div>
        <div class="flex flex-row margin-top-xl gap-xl flex-grow">
            <Panel>
                <MapBattlePreview class="map" />
                <div class="map-info-bar flex-row flex-space-between margin-top-md">
                    <div class="flex-row flex-center-items gap-sm">
                        <Icon :icon="personIcon" height="16" />
                        <span>{{ map?.playerCountMin }} - {{ map?.playerCountMax }}</span>
                    </div>
                    <div class="flex-row flex-center-items gap-sm margin-left-md">
                        <Icon :icon="gridIcon" height="16" />
                        <span>{{ map?.mapWidth }} x {{ map?.mapHeight }}</span>
                    </div>
                    <div class="flex-row gap-sm margin-left-md">
                        <TerrainIcon v-for="terrain in map?.terrain" :terrain="terrain" :key="terrain" />
                    </div>
                </div>
            </Panel>
            <Panel class="flex-grow">
                <div class="flex flex-row">
                    <div class="flex-grow">
                        <div v-for="(allyTeam, allyKey) in activeLobby?.allyTeamConfig" :key="allyKey">
                            <div>
                                <span>Team {{ Number(allyKey) + 1 }}</span>
                                <span></span>
                            </div>
                            <div>
                                <div v-for="(player, playerKey) in getPlayersInAllyTeam(allyKey)" :key="playerKey"
                                    class="flex flex-row gap-sm">
                                    <Flag class="player-flag" :countryCode="userMap.get(player.id)?.countryCode" />
                                    <span class="player-name">{{ userMap.get(player.id)?.username ?? player.id }}</span>
                                    <div class="player-status">
                                        <Icon v-if="player.assetStatus === 'ready'" :icon="checkBoldIcon" :height="14"
                                            :color="player.isReady ? '#5c0' : 'rgba(255,255,255,0.2)'" />
                                        <Icon v-else :icon="cloudDownloadIcon" :height="14" color="#fa0" />
                                    </div>
                                </div>
                                <div v-for="(bot, botId) in getBotsInAllyTeam(allyKey)" :key="botId"
                                    class="flex flex-row gap-sm" @click="removeBot(bot.id)">
                                    <Flag class="player-flag" :countryCode="'NL'" />
                                    <span class="player-name">{{ bot.name }}</span>
                                    <div class="player-status">
                                        <Icon :icon="checkBoldIcon" :height="14" :color="'#5c0'" />
                                    </div>
                                </div>
                                <button v-for="i in emptySlots(String(allyKey))" :key="`empty-${i}`" class="join-slot"
                                    @click="joinAllyTeam(String(allyKey))" style="width: 100%;">
                                    Join
                                </button>
                                <button v-if="emptySlots(String(allyKey)) > 0" @click="openAddBot(String(allyKey))">
                                    ADD BOT
                                </button>
                            </div>
                        </div>
                    </div>
                    <div class="flex flex-col gap-md">
                        <div class="flex-grow" @click="requestJoinQueue()">
                            <span>Join Queue</span>
                            <div v-for="[pos, userId] in activeLobby?.playerQueue" :key="String(pos)">
                                <Flag :countryCode="userMap.get(userId)?.countryCode" />
                                <span>{{ userMap.get(userId)?.username ?? userId }}</span>
                            </div>
                        </div>
                        <div class="flex-grow" @click="requestJoinSpectate()">
                            <span>Spectators</span>
                            <div v-for="(spec, specKey) in activeLobby?.spectators" :key="String(specKey)"
                                class="spectator-row">
                                <Flag :countryCode="userMap.get(spec.id)?.countryCode" />
                                <span>{{ userMap.get(spec.id)?.username ?? spec.id }}</span>
                            </div>
                        </div>
                    </div>
                </div>
            </Panel>
            <Panel class="flex-grow">
                chat
            </Panel>
        </div>
        <Panel class="margin-top-xl">
            <div class="flex-row flex-space-between">
                <div><Button @click="leaveLobby()" class="red">Leave</Button></div>
                <div class="flex-row gap-lg ">
                    <Checkbox label="Ready"></Checkbox>
                    <Button class="green" @click="requestStartBattle()">Start Game</Button>
                </div>
            </div>
        </Panel>
        <AddBotModal v-if="addBotOpen && activeLobby?.engineVersion && activeLobby?.gameVersion" v-model="addBotOpen"
            :engineVersion="activeLobby.engineVersion" :gameVersion="activeLobby.gameVersion" :teamId="0"
            @bot-selected="onBotSelected" />
    </div>
</template>

<script lang="ts" setup>
import { battleStore } from "@renderer/store/battle.store";
import { computed, ref } from "vue";
import { db } from "@renderer/store/db";
import { EngineAI } from "@main/content/engine/engine-version";
import { GameAI } from "@main/content/game/game-version";
import { Icon } from "@iconify/vue";
import { lobby, lobbyStore } from "@renderer/store/lobby.store";
import { onBeforeUnmount } from "vue";
import { router } from "@renderer/router";
import { useDexieLiveQuery, useDexieLiveQueryWithDeps } from "@renderer/composables/useDexieLiveQuery";
import { User } from "@main/model/user";

import AddBotModal from "@renderer/components/battle/AddBotModal.vue";
import arrowLeftIcon from "@iconify-icons/mdi/arrow-left";
import Button from "@renderer/components/controls/Button.vue";
import checkBoldIcon from "@iconify-icons/mdi/check-bold";
import Checkbox from "@renderer/components/controls/Checkbox.vue";
import cloudDownloadIcon from "@iconify-icons/mdi/cloud-download";
import Flag from "@iconify-icons/mdi/flag";
import gridIcon from "@iconify-icons/mdi/grid";
import MapBattlePreview from "@renderer/components/maps/MapBattlePreview.vue";
import Panel from "@renderer/components/common/Panel.vue";
import pencilOutlineIcon from "@iconify-icons/mdi/pencil-outline";
import personIcon from "@iconify-icons/mdi/account";
import TerrainIcon from "@renderer/components/maps/filters/TerrainIcon.vue";
import Textbox from "@renderer/components/controls/Textbox.vue";

const isEditingLobbyName = ref(false);
const newLobbyName = ref(lobbyStore.activeLobby?.name);
const activeLobby = computed(() => lobbyStore.activeLobby);
const addBotOpen = ref(false);
const addBotAllyKey = ref("0");

const map = useDexieLiveQueryWithDeps([() => battleStore.battleOptions.map], () => {
    if (!battleStore.battleOptions.map) return;
    return db.maps.get(battleStore.battleOptions.map.springName);
});

function getPlayersInAllyTeam(allyKey: string) {
    return Object.values(lobbyStore.activeLobby?.players || {}).filter((player) => player.allyTeam === allyKey);
}

async function joinAllyTeam(allyKey: string) {
    await lobby.requestJoinAllyTeam(allyKey);
}

async function requestStartBattle() {
    await lobby.requestStartBattle();
}

async function requestJoinQueue() {
    await lobby.requestJoinQueue();
}

async function requestJoinSpectate() {
    await lobby.requestSpectate();
}

function downloadMap() {
    window.maps.downloadMap(lobbyStore.activeLobby!.mapName);
}

function emptySlots(allyKey: string) {
    return Math.max(0, getMaxPlayersInAllyTeam(allyKey) - countPlayersInAllyTeam(allyKey) - countBotsInAllyTeam(allyKey));
}

function getBotsInAllyTeam(allyKey: string) {
    return Object.values(lobbyStore.activeLobby?.bots || {}).filter((bot) => bot.allyTeam === allyKey);
}

function countBotsInAllyTeam(allyKey: string) {
    return getBotsInAllyTeam(allyKey).length;
}

function countPlayersInAllyTeam(allyKey: string) {
    return getPlayersInAllyTeam(allyKey).length;
}

function getMaxPlayersInAllyTeam(allyKey: string) {
    const allyTeam = activeLobby.value?.allyTeamConfig[allyKey];
    if (!allyTeam) return 0;
    return Object.values(allyTeam.teams).reduce((sum, t) => sum + (t?.maxPlayers ?? 0), 0);
}

async function saveUpdatedLobbyname() {
    try {
        await lobby.requestUpdate({ name: newLobbyName.value });
        isEditingLobbyName.value = false;
    } catch (error) {
        console.error("Error with request lobby/update", error);
    }
}

function openAddBot(allyKey: string) {
    addBotAllyKey.value = allyKey;
    addBotOpen.value = true;
}

async function removeBot(botId: string) {
    await lobby.requestRemoveBot({
        id: botId,
    });
}

async function onBotSelected(ai: EngineAI | GameAI) {
    await lobby.requestAddBot({
        allyTeam: addBotAllyKey.value,
        shortName: ai.shortName,
        name: ai.name,
    });
    addBotOpen.value = false;
}

const allUsers = useDexieLiveQuery(() => db.users.toArray());
const userMap = computed(() => {
    const map = new Map<string, User>();
    if (allUsers.value) {
        for (const user of allUsers.value) {
            map.set(user.userId, user);
        }
    }
    return map;
});

function leaveLobby() {
    lobby.requestLeaveLobby();
    router.push("/play/customLobbies");
}

onBeforeUnmount(() => {
    leaveLobby();
});

</script>

<style>
.datagrid {
    display: grid;
    grid-template-columns: 15% 1fr;
    height: auto;
}

.datagridstripe {
    background-color: #00000033;
}

.map {
    width: 100%;
    height: 200px;
    object-fit: cover;
}
</style>
