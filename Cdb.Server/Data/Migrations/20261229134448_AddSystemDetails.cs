using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Cdb.Server.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddSystemDetails : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "DetailsJson",
                table: "BiddingSystems",
                type: "text",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "DetailsJson",
                table: "BiddingSystems");
        }
    }
}
