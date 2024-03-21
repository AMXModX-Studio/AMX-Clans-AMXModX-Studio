#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <sqlx>
#include <reapi>
//#include <zombieplague>

#define PLUGIN "Clans"
#define VERSION "0.1"
#define AUTHOR "jbengine"

//native donate_system_get_rubles(id);
//native donate_system_set_rubles(id, amount);

// {
public plugin_natives() {
	register_native("donate_system_get_rubles", "donate_system_get_rubles");
	register_native("donate_system_set_rubles", "donate_system_set_rubles");
}

public donate_system_get_rubles(id) {
	return get_member(id, m_iAccount);
}

public donate_system_set_rubles(id, amount) {
	return rg_add_account(id, amount);
}
// }

enum _:eSQLData
{
	HOST[64],
	USER[64],
	PASSWORD[64],
	DATABASE[64],
	TABLE_CLANS[64],
	TABLE_PLAYER[64]
};
new g_SqlData[eSQLData], Handle:g_hSqlTuple, Handle:g_hSqlConnect, g_Error[512];

enum _:eCvarPoint
{
	CV_HOST,
	CV_USER,
	CV_PASSWORD,
	CV_DATABASE,
	CV_TABLE_CLANS,
	CV_TABLE_PLAYER,

	CV_PRICE_CREATE,
	CV_PRICE_UPGRADE,
	CV_PRICE_MAX,

	CV_BANK,
	CV_BANK_UPGRADE,

	CV_LIMIT_1,
	CV_LIMIT_2,
	CV_LIMIT_3
};
new g_pCvar[eCvarPoint];

enum
{
	WITHOUT,
	WITHIN,
	HELPER,
	VICE,
	LEADER
};
enum _:ePlayerData
{
	ID,
	CLAN_ID,
	STATUS
};
new g_iPlayerData[MAX_PLAYERS + 1][ePlayerData], g_iMenuPosition[MAX_PLAYERS + 1], g_iStat[MAX_PLAYERS], g_iMenuPlayers[MAX_PLAYERS + 1][MAX_PLAYERS + 1], iClanInvite[MAX_PLAYERS + 1];

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	new configsDir[64]
	get_configsdir(configsDir, charsmax(configsDir))
	server_cmd("exec %s/zp_clans.cfg", configsDir);
	
	/*g_SqlData[HOST] = "localhost";
	g_SqlData[USER] = "root";
	g_SqlData[PASSWORD] = "admin";
	g_SqlData[DATABASE] = "zp";
	g_SqlData[TABLE_CLANS] = "clans";
	g_SqlData[TABLE_PLAYER] = "players";*/

	register_clcmd("say /clan", "@ClCmd_Clan");
	register_clcmd("team_say /clan", "@ClCmd_Clan");
	register_clcmd("/clan", "@ClCmd_Clan");
	register_clcmd("clan", "@ClCmd_Clan");

	register_clcmd("cmd_create", "cmd_create");

	register_menucmd(register_menuid("Show_MainMenu"), KEYS, "Handle_MainMenu");
	register_menucmd(register_menuid("Show_BankMenu"), KEYS, "Handle_BankMenu");
	register_menucmd(register_menuid("Show_PlayerMenu"), KEYS, "Handle_PlayerMenu");
	register_menucmd(register_menuid("Show_ManageMenu"), KEYS, "Handle_ManageMenu");
	register_menucmd(register_menuid("@ManagePlayer"), KEYS, "Handle_ManagePlayerMenu");
	register_menucmd(register_menuid("@Invite"), KEYS, "Handle_InviteMenu");
}

public plugin_cfg()
{
	g_pCvar[CV_HOST] = register_cvar("cl_host", "1.1.1.1");
	g_pCvar[CV_USER] = register_cvar("cl_user", "root");
	g_pCvar[CV_PASSWORD] = register_cvar("cl_pass", "");
	g_pCvar[CV_DATABASE] = register_cvar("cl_db", "db_name");
	g_pCvar[CV_TABLE_CLANS] = register_cvar("cl_table_clans", "clans");
	g_pCvar[CV_TABLE_PLAYER] = register_cvar("cl_table_players", "players");

	g_pCvar[CV_PRICE_CREATE] = register_cvar("cl_price_create", "50");
	g_pCvar[CV_PRICE_UPGRADE] = register_cvar("cl_price_update", "100");
	g_pCvar[CV_PRICE_MAX] = register_cvar("cl_price_max", "500");

	g_pCvar[CV_BANK] = register_cvar("cl_bank", "50000");
	g_pCvar[CV_BANK_UPGRADE] = register_cvar("cl_bank_upgrade", "50000");
	
	g_pCvar[CV_LIMIT_1] = register_cvar("cl_limit1", "10");
	g_pCvar[CV_LIMIT_2] = register_cvar("cl_limit2", "15");
	g_pCvar[CV_LIMIT_3] = register_cvar("cl_limit3", "30");

	@GetCvars();
}

@GetCvars()
{
	get_pcvar_string(g_pCvar[CV_HOST], g_SqlData[HOST], charsmax(g_SqlData[HOST]));
	get_pcvar_string(g_pCvar[CV_USER], g_SqlData[USER], charsmax(g_SqlData[USER]));
	get_pcvar_string(g_pCvar[CV_PASSWORD], g_SqlData[PASSWORD], charsmax(g_SqlData[PASSWORD]));
	get_pcvar_string(g_pCvar[CV_DATABASE], g_SqlData[DATABASE], charsmax(g_SqlData[DATABASE]));
	get_pcvar_string(g_pCvar[CV_TABLE_CLANS], g_SqlData[TABLE_CLANS], charsmax(g_SqlData[TABLE_CLANS]));
	get_pcvar_string(g_pCvar[CV_TABLE_PLAYER], g_SqlData[TABLE_PLAYER], charsmax(g_SqlData[TABLE_PLAYER]));

	g_hSqlTuple = SQL_MakeDbTuple(g_SqlData[HOST], g_SqlData[USER], g_SqlData[PASSWORD], g_SqlData[DATABASE]);
	
	new ErrorCode;
	g_hSqlConnect = SQL_Connect(g_hSqlTuple,ErrorCode,g_Error,511);

	if(g_hSqlConnect == Empty_Handle)
		set_fail_state(g_Error);

	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"CREATE TABLE IF NOT EXISTS %s \
		( \
			ID INT NOT NULL AUTO_INCREMENT , \
			Clan VARCHAR( 32 ) NOT NULL, \
			Lvl INT NOT NULL, \
			Bank INT NOT NULL, \
			PRIMARY KEY ( ID ) \
		); \
		", g_SqlData[TABLE_CLANS]);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,charsmax(g_Error));
		set_fail_state(g_Error);
	}
	SQL_FreeHandle(Query);

	Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"CREATE TABLE IF NOT EXISTS %s \
		( \
			ID INT NOT NULL AUTO_INCREMENT , \
			SteamID VARCHAR( 32 ) NOT NULL, \
			Name VARCHAR( 32 ) NOT NULL, \
			ClanID INT NOT NULL, \
			Status INT NOT NULL, \
			PRIMARY KEY ( ID ) \
		); \
		", g_SqlData[TABLE_PLAYER]);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,charsmax(g_Error));
		set_fail_state(g_Error);
	}
	SQL_FreeHandle(Query);
}

@ClCmd_Clan(iPlayer)
{
	return Show_MainMenu(iPlayer);
}

Show_MainMenu(iPlayer)
{
	new szMenu[512], iKeys = (1<<9), 
	iLen = formatex(szMenu, charsmax(szMenu), "\wменю Кланов^nВаш баланс: %d^n", donate_system_get_rubles(iPlayer));

	if(g_iPlayerData[iPlayer][STATUS] == WITHOUT)
	{
		if(donate_system_get_rubles(iPlayer) >= get_pcvar_num(g_pCvar[CV_PRICE_CREATE]))
		{
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[1] \yСоздать клан \r[%d]^n", get_pcvar_num(g_pCvar[CV_PRICE_CREATE]));
			iKeys |= (1<<0);
		}
		else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[1] \dСоздать клан \r[%d]^n", get_pcvar_num(g_pCvar[CV_PRICE_CREATE]));

		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[2] Топ кланов^n");
		//iKeys |= (1<<1);

		formatex(szMenu[iLen], charsmax(szMenu) - iLen, "^n\r[0] \yВыход");
	}
	else
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\yКлан: \r%s ^n\yУровень: %d^n\yДолжность: \r%s^n^n", @GetClanName(g_iPlayerData[iPlayer][CLAN_ID]), @GetClanLvl(g_iPlayerData[iPlayer][CLAN_ID]), @GetRuleName(g_iPlayerData[iPlayer][STATUS]));
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[1] \dБанк^n");
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[2] \yУчастники клана^n");
		iKeys |= (1<<1);

		if(g_iPlayerData[iPlayer][STATUS] > WITHIN)
		{
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[3] \yУправление кланом^n");
			iKeys |= (1<<2);
		}

		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "^n\r[0] Выход");
	}
	return show_menu(iPlayer, iKeys, szMenu, -1, "Show_MainMenu");
}

public Handle_MainMenu(iPlayer, iKey)
{
	if(g_iPlayerData[iPlayer][STATUS] == WITHOUT)
	{
		switch(iKey)
		{
			case 0: 
			{
				@CreateClan(iPlayer);
			}
			case 1: @Stats(iPlayer);
		}
	}
	else 
	{
		switch(iKey)
		{
			case 0: Show_BankMenu(iPlayer, g_iMenuPosition[iPlayer] = 0);
			case 1: ClCmd_PlayerMenu(iPlayer, g_iStat[iPlayer] = 1);
			case 2: Show_ManageMenu(iPlayer);
		}
	}
	return PLUGIN_HANDLED;
}

Show_BankMenu(iPlayer, iPos)
{
	new szMenu[512], iKeys = (1<<0|1<<2|1<<8|1<<9), 
	iLen = formatex(szMenu, charsmax(szMenu), "\wБанк клана^nБаланс: %d^n^n", @GetBalans(g_iPlayerData[iPlayer][CLAN_ID]));
	switch(iPos)
	{
		case 0:
		{
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[1] \yПополнить^n");
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[2] \yСнять^n");
		}
		case 1:
		{
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[1] \yПополнить на 1000 Аммо");
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[2] \yПополнить на 5000 Аммо");
		}
		case 2:
		{
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[1] \yСнять 1000 Аммо");
			iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[2] \yСнять 5000 Аммо");
		}
	}
	
	
	iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "^n\r[9] \yНазад");
	formatex(szMenu[iLen], charsmax(szMenu) - iLen, "^n\r[0] \yВыход");
	
	return show_menu(iPlayer, iKeys, szMenu, -1, "Show_BankMenu");
}

public Handle_BankMenu(iPlayer, iKey)
{
	switch(g_iMenuPosition[iPlayer])
	{
		case 0:
		{
			switch(iKey)
			{
				case 0:
				{
					return Show_BankMenu(iPlayer, g_iMenuPosition[iPlayer] = 1);
				}
				case 1:
				{
					return Show_BankMenu(iPlayer, g_iMenuPosition[iPlayer] = 2);
				}
			}
		}
		case 1:
		{
			switch(iKey)
			{
				case 0:
				{
					@Deposit(iPlayer, 0);
				}
				case 1:
				{
					@Deposit(iPlayer, 1);
				}
			}
		}
		case 2:
		{
			switch(iKey)
			{
				case 0: 
				{
					@Draw(iPlayer, 0);
				}
				case 1:
				{
					@Draw(iPlayer, 1);
				}
			}
		}
	}
	switch(iKey)
	{
		case 8:
		{
			if(g_iMenuPosition[iPlayer])
			{
				return Show_BankMenu(iPlayer, g_iMenuPosition[iPlayer] = 0);
			}
			else 
			{
				return Show_MainMenu(iPlayer);
			}
		}
	}
	return PLUGIN_HANDLED;
}

ClCmd_PlayerMenu(iPlayer, iStatus)
	{return Show_PlayerMenu(iPlayer, g_iMenuPosition[iPlayer] = 0, iStatus);}

Show_PlayerMenu(iPlayer, iPos, iStatus)
{
	if(iPos < 0) return Show_MainMenu(iPlayer);
	new iPlayersNum, iClan = g_iPlayerData[iPlayer][CLAN_ID];
	for(new i = 1; i <= MaxClients; i++)
	{
		if(!is_user_connected(i)) continue;
		if(iStatus)
		{
			if(g_iPlayerData[i][CLAN_ID] != iClan) continue;
			g_iMenuPlayers[iPlayer][iPlayersNum++] = i;
		}
		else 
		{
			if(g_iPlayerData[i][CLAN_ID]) continue;
			g_iMenuPlayers[iPlayer][iPlayersNum++] = i;
		}
		
	}
	new iStart = iPos * 8;
	if(iStart > iPlayersNum) iStart = iPlayersNum;
	iStart = iStart - (iStart % 8);
	g_iMenuPosition[iPlayer] = iStart / 8;
	new iEnd = iStart + 8;
	if(iEnd > iPlayersNum) iEnd = iPlayersNum;
	new szMenu[512], iLen, iPagesNum = (iPlayersNum / 8 + ((iPlayersNum % 8) ? 1 : 0));
	switch(iPagesNum)
	{
		case 0:
		{
			color_chat(iPlayer, "^3* ^1Нет подходящих игроков");
			return PLUGIN_HANDLED;
		}
		default: iLen = formatex(szMenu, charsmax(szMenu), "\w%s^n^n", iStatus ? "Участники клана [Online]" : "Выберите игрока");
	}
	new szName[32], i, iKeys = (1<<9), b;
	for(new a = iStart; a < iEnd; a++)
	{
		i = g_iMenuPlayers[iPlayer][a];
		get_user_name(i, szName, charsmax(szName));
		if(iStatus)
		{
			if(g_iPlayerData[iPlayer][STATUS] > g_iPlayerData[i][STATUS])
			{
				iKeys |= (1<<b);
				iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[%d] \y%s [Управление]", ++b, szName);
			}
			else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[%d] \y%s", ++b, szName);
		}
		else 
		{
			if(g_iPlayerData[iPlayer][STATUS] > WITHIN)
			{
				iKeys |= (1<<b);
				iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[%d] \y%s", ++b, szName);
			}
			else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[%d] \y%s", ++b, szName);
		}
	}
	if(iEnd < iPlayersNum)
	{
		iKeys |= (1<<8)
		formatex(szMenu[iLen], charsmax(szMenu) - iLen, "^n\y9. \wДалее^n\y0. \wНазад")
	}
	else formatex(szMenu[iLen], charsmax(szMenu) - iLen, "^n\y0. \wНазад")
	return show_menu(iPlayer, iKeys, szMenu, -1, "Show_PlayerMenu");
}

public Handle_PlayerMenu(iPlayer, iKey)
{
	switch(iKey)
	{
		case 8: return Show_PlayerMenu(iPlayer, ++g_iMenuPosition[iPlayer], g_iStat[iPlayer]);
		case 9: return Show_PlayerMenu(iPlayer, --g_iMenuPosition[iPlayer], g_iStat[iPlayer]);
		default:
		{
			new iTarget = g_iMenuPlayers[iPlayer][g_iMenuPosition[iPlayer] * 8 + iKey];
			if(g_iStat[iPlayer])
			{
				@Invite(iTarget, g_iPlayerData[iPlayer][CLAN_ID]);
			}
			else 
			{
				@ManagePlayer(iPlayer, iTarget);
			}
		}
	}
	return Show_MainMenu(iPlayer);
}

Show_ManageMenu(iPlayer)
{
	new szMenu[512], iKeys = (1<<8|1<<9),
	iLen = formatex(szMenu, charsmax(szMenu), "\wУправление кланом^n^n");

	if(g_iPlayerData[iPlayer][STATUS] == LEADER && (@GetClanLvl(g_iPlayerData[iPlayer][CLAN_ID]) < 9 && donate_system_get_rubles(iPlayer) >= get_pcvar_num(g_pCvar[CV_PRICE_UPGRADE]) || @GetClanLvl(g_iPlayerData[iPlayer][CLAN_ID]) == 9 && donate_system_get_rubles(iPlayer) >= get_pcvar_num(g_pCvar[CV_PRICE_MAX])))
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[1] \yПоднять уровень клана^n");
		iKeys |= (1<<0);
	}
	else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[1] Поднять уровень клана^n");

	if(g_iPlayerData[iPlayer][STATUS] > WITHIN && @GetPlayerNum(g_iPlayerData[iPlayer][CLAN_ID]) < @GetMaxPlayer(g_iPlayerData[iPlayer][CLAN_ID]))
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[2] \yПригласить в клан^n");
		iKeys |= (1<<1);
	}
	else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[2] Пригласить в клан^n");

	if(g_iPlayerData[iPlayer][STATUS] == LEADER)
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[3] \yРаспустить клан^n");
		iKeys |= (1<<2);
	}
	else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[3] \yРаспустить клан^n");

	formatex(szMenu[iLen], charsmax(szMenu) - iLen, "^n\r[9] \wНазад^n\r[0] \wВыход");
	return show_menu(iPlayer, iKeys, szMenu, -1, "Show_ManageMenu");
}

public Handle_ManageMenu(iPlayer, iKey)
{
	switch(iKey)
	{
		case 0: @LvlUp(iPlayer);
		case 1: ClCmd_PlayerMenu(iPlayer, 0);
		case 2: @DeleteClan(iPlayer, g_iPlayerData[iPlayer][CLAN_ID]);
		case 8: return Show_MainMenu(iPlayer);
		default: return PLUGIN_HANDLED;
	}
	return Show_ManageMenu(iPlayer);
}

public client_putinserver(iPlayer)
{
	g_iPlayerData[iPlayer][ID] = 0; g_iPlayerData[iPlayer][CLAN_ID] = 0, g_iPlayerData[iPlayer][STATUS] = WITHOUT;
	@GetClan(iPlayer);
}

public client_disconnected(iPlayer)
{
	if(g_iPlayerData[iPlayer][CLAN_ID])
	{
		new sNamePlayer[32];
		get_user_name(iPlayer, sNamePlayer, 31);
		
		if(!equali(sNamePlayer, @GetUserName(iPlayer)))
		{
			@SetUserName(iPlayer, sNamePlayer);
		}
	}
}

public @CreateClan(iPlayer)
{
	donate_system_set_rubles(iPlayer, donate_system_get_rubles(iPlayer) - get_pcvar_num(g_pCvar[CV_PRICE_CREATE]));
	color_chat(iPlayer, "Введите название клана");
	client_cmd(iPlayer, "messagemode cmd_create")
}

public cmd_create(iPlayer)
{
	new args[64], sSteam[32], sName[32];
	read_args(args, charsmax(args))
	remove_quotes(args);

	get_user_authid(iPlayer, sSteam, 31);
	get_user_name(iPlayer, sName, 31);

	new Handle:Query = SQL_PrepareQuery(g_hSqlConnect, 
	"INSERT INTO %s (Clan, Lvl, Bank) VALUES ('%s', 1, 0);", g_SqlData[TABLE_CLANS], args);

	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	
	SQL_FreeHandle(Query);

	Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"SELECT * FROM %s WHERE Clan = '%s'", g_SqlData[TABLE_CLANS], args
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	if(SQL_NumResults(Query) > 0 )
	{
		g_iPlayerData[iPlayer][CLAN_ID] = SQL_ReadResult(Query, 0);
		g_iPlayerData[iPlayer][STATUS] = LEADER;
	}
	SQL_FreeHandle(Query);

	Query = SQL_PrepareQuery(g_hSqlConnect, 
	"INSERT INTO %s (SteamID, Name, ClanID, Status) VALUES ('%s', '%s', %d, %d);", g_SqlData[TABLE_PLAYER], sSteam, sName, g_iPlayerData[iPlayer][CLAN_ID], LEADER);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	
	return Show_MainMenu(iPlayer);
}

public @GetClan(iPlayer)
{
	new sSteam[32];
	get_user_authid(iPlayer, sSteam, 31);
	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"SELECT * FROM %s WHERE SteamID = '%s'", g_SqlData[TABLE_PLAYER], sSteam
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
		return;
	}
	if(SQL_NumResults(Query) > 0 )
	{
		g_iPlayerData[iPlayer][ID] = SQL_ReadResult(Query, 0);
		g_iPlayerData[iPlayer][CLAN_ID] = SQL_ReadResult(Query, 2);
		g_iPlayerData[iPlayer][STATUS] = SQL_ReadResult(Query, 3);
	}
	SQL_FreeHandle(Query);
	client_print(0, print_console, "[zp clan] Get Clan");
}

public @GetClanName(iClan)
{
	new szName[32], Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"SELECT Clan FROM %s WHERE ID = %d", g_SqlData[TABLE_CLANS], iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	if(SQL_NumResults(Query) > 0 )
	{
		SQL_ReadResult(Query, 0, szName, charsmax(szName));
	}
	SQL_FreeHandle(Query);

	return szName;
}

public @GetClanLvl(iClan)
{
	new iLvl, Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"SELECT Lvl FROM %s WHERE ID = %d", g_SqlData[TABLE_CLANS], iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	if(SQL_NumResults(Query) > 0 )
	{
		iLvl = SQL_ReadResult(Query, 0);
	}
	SQL_FreeHandle(Query);

	return iLvl;
}

public @LvlUp(iPlayer)
{
	new iClan = g_iPlayerData[iPlayer][CLAN_ID], 
	iPlayerMoney = donate_system_get_rubles(iPlayer), 
	iPrice = @GetClanLvl(iClan) < 9 ? get_pcvar_num(g_pCvar[CV_PRICE_UPGRADE]) : get_pcvar_num(g_pCvar[CV_PRICE_MAX]);
	if(iPlayerMoney >= iPrice)
	{
		@SetClanLvl(iClan, @GetClanLvl(iClan) + 1);
		donate_system_set_rubles(iPlayer, iPlayerMoney - iPrice);
	}
}

public @SetClanLvl(iClan, iLvl)
{
	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect,
		"UPDATE %s SET Lvl = %d WHERE ID = %d",
		g_SqlData[TABLE_CLANS], iLvl, iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	SQL_FreeHandle(Query);
}

public @GetPlayerNum(iClan)
{
	new iPlayerNum, Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect,
		"SELECT * FROM %s WHERE ClanID = %d",
		g_SqlData[TABLE_PLAYER], iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	if(SQL_NumResults(Query) > 0 )
	{
		iPlayerNum = SQL_NumResults(Query);
	}
	SQL_FreeHandle(Query);
	return iPlayerNum;
}

public @GetRuleName(iStatus)
{
	new szName[32];
	switch(iStatus)
	{
		case WITHOUT: format(szName, 31, "Без клана");
		case WITHIN: format(szName, 31, "Участник");
		case HELPER: format(szName, 31, "Помощник");
		case VICE: format(szName, 31, "Заместитель");
		case LEADER: format(szName, 31, "Лидер");
	}
	return szName;
}

public @DeleteClan(iPlayer, iClan)
{
	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"DELETE FROM %s WHERE ClanID = %d",
		g_SqlData[TABLE_PLAYER], iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}

	for(new i = 0; i <= 33; i++)
	{
		if(is_user_connected(i) && g_iPlayerData[i][CLAN_ID] == iClan)
		{
			g_iPlayerData[i][ID] = 0;
			g_iPlayerData[i][CLAN_ID] = 0;
			g_iPlayerData[i][STATUS] = 0;
		}
	}

	Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"DELETE FROM %s WHERE ID = %d",
		g_SqlData[TABLE_CLANS], iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	SQL_FreeHandle(Query);
}

public @GetMaxPlayer(iClan)
{
	new iLvl, iMaxPlayer, Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"SELECT Lvl FROM %s WHERE ID = %d",
		g_SqlData[TABLE_CLANS], iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	if(SQL_NumResults(Query))
	{
		iLvl = SQL_ReadResult(Query, 0);
	}
	switch(iLvl)
	{
		case 1,2,3,4,5,6: iMaxPlayer = get_pcvar_num(g_pCvar[CV_LIMIT_1]);
		case 7,8,9: iMaxPlayer = get_pcvar_num(g_pCvar[CV_LIMIT_2]);
		case 10: iMaxPlayer = get_pcvar_num(g_pCvar[CV_LIMIT_3])
	}
	return iMaxPlayer;
}

@Invite(iPlayer, iClan)
{
	iClanInvite[iPlayer] = iClan;
	new szMenu[512], iKeys = (1<<0|1<<1),
	iLen = formatex(szMenu, charsmax(szMenu), "\wВас приглашают в клан \y%s^n^n", @GetClanName(iClan));

	iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[1] \yПринять^n");
	iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[2] \yотклонить^n");

	return show_menu(iPlayer, iKeys, szMenu, -1, "@Invite");
}

public Handle_InviteMenu(iPlayer, iKey)
{
	switch(iKey)
	{
		case 0: @SetClan(iPlayer, iClanInvite[iPlayer]);
	}
	return PLUGIN_HANDLED;
}

@ManagePlayer(iPlayer, iTarget)
{
	new iClan = g_iPlayerData[iPlayer][CLAN_ID], 
	iPlayerStatus = g_iPlayerData[iPlayer][STATUS], 
	iTargetStatus = g_iPlayerData[iTarget][STATUS], 
	szMenu[512], iKeys = (1<<8|1<<9),
	iLen = formatex(szMenu, charsmax(szMenu), "\wУправление игроком^n^n");

	if(iPlayerStatus == LEADER && iTargetStatus != VICE && @GetStuff(VICE, iClan) < 1)
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[1] \yНазначить Заместителем");
		iKeys |= (1<<0);
	}
	else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[1] Назначить Заместителем");

	if(iPlayerStatus >= VICE && iTargetStatus < VICE && @GetStuff(HELPER, iClan) < 2)
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[2] \yНазначить Помощником");
		iKeys |= (1<<1);
	}
	else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[2] Назначить Помощником");

	if(iPlayerStatus >= VICE)
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[3] \yСнять с должности");
		iKeys |= (1<<2);
	}
	else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[3] Снять с должности");

	if(iPlayerStatus >= HELPER)
	{
		iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\r[4] \yИсключить");
		iKeys |= (1<<3);
	}
	else iLen += formatex(szMenu[iLen], charsmax(szMenu) - iLen, "\d[4] Исключить");

	return show_menu(iPlayer, iKeys, szMenu, -1, "@ManagePlayer")
}

public Handle_ManagePlayerMenu(iPlayer, iKey)
{
	new iTarget = g_iMenuPlayers[iPlayer][g_iMenuPosition[iPlayer] * 8 + iKey];

	switch(iKey)
	{
		case 0: @SetStuff(iTarget, VICE);
		case 1: @SetStuff(iTarget, HELPER);
		case 2: @SetStuff(iTarget, WITHIN);
		case 3: @SetStuff(iTarget, WITHOUT);
		case 8: return Show_MainMenu(iPlayer);
	}
	return PLUGIN_HANDLED;
}

public @SetClan(iPlayer, iClan)
{
	new sSteam[32], sName[32];
	get_user_authid(iPlayer, sSteam, 31);
	get_user_name(iPlayer, sName, 31);
	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"INSERT INTO %s (SteamId, Name, ClanID, Status) VALUES ('%s', '%s' %d, 1);", 
		g_SqlData[TABLE_PLAYER], sSteam, sName, iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
		return;
	}
	if(SQL_NumResults(Query) > 0 )
	{
	}
	SQL_FreeHandle(Query);
}

public @GetStuff(iRule, iClan)
{
	new iPlayerNum, Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect,
		"SELECT * FROM %s WHERE ClanID = %d AND Status = %d",
		g_SqlData[TABLE_PLAYER], iClan, iRule
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	if(SQL_NumResults(Query) > 0 )
	{
		iPlayerNum = SQL_NumResults(Query);
	}
	return iPlayerNum;
}

public @SetStuff(iPlayer, iRule)
{
	
	new sSteam[32], Handle:Query;
	get_user_authid(iPlayer, sSteam, 31);
	if(iRule)
	{
		Query = SQL_PrepareQuery(
			g_hSqlConnect, 
			"UPDATE %s SET Status = %d WHERE SteamId = '%s'",
			g_SqlData[TABLE_PLAYER], iRule, sSteam
		);
		if(!SQL_Execute(Query))
		{
			SQL_QueryError(Query,g_Error,511);
			log_amx(g_Error);
		}
	}
	else 
	{
		Query = SQL_PrepareQuery(
			g_hSqlConnect,
			"DELETE FROM %s WHERE SteamId = '%s'",
			g_SqlData[TABLE_PLAYER], sSteam
		);
		if(!SQL_Execute(Query))
		{
			SQL_QueryError(Query,g_Error,511);
			log_amx(g_Error);
		}
	}
	SQL_FreeHandle(Query);
}

public @Stats(iPlayer)
{
	return;
}

public @GetBalans(iClan)
{
	new iBalans, Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect,
		"SELECT * FROM %s WHERE ID = %d", g_SqlData[TABLE_CLANS], iClan
	);
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	if(SQL_NumResults(Query))
	{
		iBalans = SQL_ReadResult(Query, 3);
	}
	return iBalans
}

public @SetBalans(iClan, iMoney)
{
	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect, 
		"UPDATE %s SET Bank = %d WHERE ID = %d", g_SqlData[TABLE_CLANS], iMoney, iClan
	)
	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}
	SQL_FreeHandle(Query);
}

public @Deposit(iPlayer, iCount)
{
	new iPlayerAmmo = /*zp_get_user_ammo_packs*/get_member(iPlayer, m_iAccount), iMoney = iCount ? 1000 : 5000;
	if(iPlayerAmmo >=iMoney)
	{
		/*zp_set_user_ammo_packs*/rg_add_account(iPlayer, iPlayerAmmo - iMoney);
		@SetBalans(g_iPlayerData[iPlayer][CLAN_ID], @GetBalans(g_iPlayerData[iPlayer][CLAN_ID]) + iMoney);
	}
}

public @Draw(iPlayer, iCount)
{
	new iPlayerAmmo = /*zp_get_user_ammo_packs*/get_member(iPlayer, m_iAccount), iMoney = iCount ? 1000 : 5000;
	if(@GetBalans(g_iPlayerData[iPlayer][CLAN_ID]) >= iMoney)
	{
		/*zp_set_user_ammo_packs*/rg_add_account(iPlayer, iPlayerAmmo + iMoney);
		@SetBalans(g_iPlayerData[iPlayer][CLAN_ID], @GetBalans(g_iPlayerData[iPlayer][CLAN_ID]) - iMoney);
	}
}

public @GetUserName(iPlayer)
{
	new sSteam[32], sNameSql[32];
	get_user_authid(iPlayer, sSteam, 31);
	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect,
		"SELECT Name FROM %s WHERE SteamID = '%s'",
		g_SqlData[TABLE_PLAYER], sSteam
	);

	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}

	if(SQL_NumResults(Query))
	{
		SQL_ReadResult(Query, 0, sNameSql, 31);
	}
	SQL_FreeHandle(Query);
	return sNameSql;
}

@SetUserName(iPlayer, sName[])
{
	new sSteam[32];
	get_user_authid(iPlayer, sSteam, 31);
	new Handle:Query = SQL_PrepareQuery(
		g_hSqlConnect,
		"UPDATE %s SET Name = %s WHERE SteamID = '%s'",
		g_SqlData[TABLE_PLAYER], sName, sSteam
	);

	if(!SQL_Execute(Query))
	{
		SQL_QueryError(Query,g_Error,511);
		log_amx(g_Error);
	}

	if(SQL_NumResults(Query))
	{
		SQL_ReadResult(Query, 0, sName, 31);
	}
	SQL_FreeHandle(Query);
}

stock color_chat(pPlayer, const szMessage[], any:...)
{
	new szBuffer[190];
	if(numargs() > 2) vformat(szBuffer, charsmax(szBuffer), szMessage, 3);
	else copy(szBuffer, charsmax(szBuffer), szMessage);
	while(replace(szBuffer, charsmax(szBuffer), "!y", "^1")) {}
	while(replace(szBuffer, charsmax(szBuffer), "!t", "^3")) {}
	while(replace(szBuffer, charsmax(szBuffer), "!g", "^4")) {}
	switch(pPlayer)
	{
		case 0:
		{
			for(new iPlayer = 1; iPlayer <= get_maxplayers(); iPlayer++)
			{
				if(!is_user_connected(iPlayer)) continue;
				engfunc(EngFunc_MessageBegin, MSG_ONE_UNRELIABLE, 76, {0.0, 0.0, 0.0}, iPlayer);
				write_byte(iPlayer);
				write_string(szBuffer);
				message_end();
			}
		}
		default:
		{
			engfunc(EngFunc_MessageBegin, MSG_ONE_UNRELIABLE, 76, {0.0, 0.0, 0.0}, pPlayer);
			write_byte(pPlayer);
			write_string(szBuffer);
			message_end();
		}
	}
}
